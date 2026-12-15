'use strict';
// Build one Power Apps V2 definition. Inline the accepted minute-exact reader;
// never call or modify the published advisory Flow or reuse its owner connection.
const fs = require('node:fs');
const path = require('node:path');
const bridge = fs.readFileSync(path.join(__dirname, '../SchedulingAvailabilityBridge/definition.json'), 'utf8');
const secure = {secureData:{properties:['inputs','outputs']}};
const after = (name, states = ['Succeeded']) => name ? {[name]:states} : {};
const req = "body('Parse_request_json_text')";
const start = "triggerBody()?['text_1']", end = "triggerBody()?['text_2']";
const operation = req + "?['requestId']";
const onsite = "equals(" + req + "?['interviewMode'], 'onsite')";
const status = (value, previous) => ({type:'SetVariable', inputs:{name:'bookingState',value},runAfter:after(previous)});
const gate = (expression,actions,previous,otherwise={}) =>
    ({type:'If',expression,actions,else:{actions:otherwise},runAfter:after(previous)});
function connector(connectionName, operationId, parameters, previous) {
    return {type:'OpenApiConnection',inputs:{host:{connectionName,operationId,
        apiId:'/providers/Microsoft.PowerApps/apis/'+connectionName},parameters,
        authentication:"@parameters('$authentication')",retryPolicy:{type:'none'}},
        runtimeConfiguration:secure,runAfter:after(previous)};
}
function server(command, previous, event) {
    const args = {actionName:'os_sr_flowbook','item/Command':command,'item/OperationId':'@'+operation,
        'item/CandidateId':'@'+req+"?['candidateId']",'item/TaId':'@'+req+"?['taId']",
        'item/Room':'@coalesce('+req+"?['locationId'], '')",'item/Mode':'@'+req+"?['interviewMode']",
        'item/StartUtc':'@'+start,'item/EndUtc':'@'+end};
    if (event) args['item/EventId'] = event;
    return connector('shared_commondataserviceforapps','PerformUnboundAction',args,previous);
}
const graph = (method,url,previous,body) => connector('shared_webcontents','InvokeHttp',
    {'request/method':method,'request/url':url,...(body ? {'request/body':body,'request/headers':{'Content-Type':'application/json'}} : {})},previous);
function build() {
    const d = JSON.parse(bridge);
    const schema = d.triggers.manual.inputs.schema;
    for (const [key,title] of [['text_1','selectedStartUtc'],['text_2','selectedEndUtc'],['text_3','operation']]) {
        schema.properties[key] = {...schema.properties.text,title};
        schema.required.push(key);
    }
    const root = d.actions;
    root.Initialize_booking = {type:'InitializeVariable',inputs:{variables:[
        {name:'bookingState',type:'string',value:"@if(equals(triggerBody()?['text_3'],'Reconcile'),'ReconciliationRequired','NotBooked')"}]},runAfter:root.Try_request.runAfter};
    root.Try_request.runAfter = after('Initialize_booking');
    const runtime = root.Try_request.actions.Runtime_enabled_gate;
    if (!runtime.expression.includes('equals(false, true)')) throw Error('Disabled runtime gate required');
    const caller = runtime.actions.Verified_platform_caller_gate;
    const chain = caller.actions;
    // Verify the same delegated Graph principal before the calendar read.
    caller.actions = {
        Read_organizer:graph('GET','/v1.0/me?$select=id,mail'),
        Same_caller:gate("@and(not(empty(json(string(body('Read_organizer')))?['mail'])), equals(toLower(json(string(body('Read_organizer')))?['id']), toLower(first(body('Get_invoker_systemuser')?['value'])?['azureactivedirectoryobjectid'])))",
            chain,'Read_organizer',{Organizer_refused:structuredClone(caller.else.actions.Set_caller_unauthorized_result_override)})
    };
    const command = "triggerBody()?['text_3']";
    // Recovery cannot enter the create branch, even when the original window is still free.
    const same = caller.actions.Same_caller;
    same.actions = {New_attempt:gate("@equals("+command+",'Book')",chain,null,{
        Recovery_request:gate("@equals("+command+",'Reconcile')",{Recovery:status('LookupRequired')})
    })};
    const result = "json(variables('resultJson'))";
    const fresh = "greater(ticks("+result+"?['expiresAtUtc']), ticks(utcNow()))";
    const valid = "@and(equals("+command+",'Book'),"+fresh+",equals("+result+"?['state'],'Available'),equals("+result+"?['requestId'],toLower("+operation+")),equals(length(body('Containing_window')),1),greater(ticks("+start+"),ticks(utcNow())),greater(ticks("+end+"),ticks("+start+")))";
    const event = {
        subject:'Round 1 interview',
        transactionId:'@toLower('+operation+')',
        start:{dateTime:"@formatDateTime("+start+",'yyyy-MM-ddTHH:mm:ss')",timeZone:'UTC'},
        end:{dateTime:"@formatDateTime("+end+",'yyyy-MM-ddTHH:mm:ss')",timeZone:'UTC'},
        attendees:"@if("+onsite+",createArray(outputs('Candidate_attendee'),outputs('Ta_attendee'),outputs('Room_attendee')),createArray(outputs('Candidate_attendee'),outputs('Ta_attendee')))"
    };
    const attendee = (key,previous,resource=false) => ({type:'Compose',inputs:{
        emailAddress:{address:"@body('Claim')?['"+key+"']"},type:resource?'resource':'required'},
        runtimeConfiguration:secure,runAfter:after(previous)});
    const create = graph('POST','/v1.0/me/events',null,"@string(outputs('Event_body'))");
    const checkpoint = server('Observe',null,"@json(string(body('Create_event')))?['id']");
    const finish = server('Complete',null,"@json(string(body('Create_event')))?['id']");
    const dispatch = {
        Create_event:create,
        Has_event_id:gate("@and(not(empty(json(string(body('Create_event')))?['id'])),equals(toLower(coalesce(json(string(body('Create_event')))?['transactionId'],'')),toLower("+operation+")))",{
            Observe:checkpoint,
            Verified:gate("@and(equals(body('Observe')?['State'],'Verified'),equals(toLower(body('Observe')?['OperationId']),toLower("+operation+")))",{
                Complete:finish,
                Finished:gate("@and(equals(body('Complete')?['State'],'Confirmed'),equals(toLower(body('Complete')?['OperationId']),toLower("+operation+")))",{
                    Confirmed:status('Confirmed')
                },'Complete')
            },'Observe',{Pending_resource:status("@if(equals(body('Observe')?['State'],'RoomPending'),'RoomPending','ReconciliationRequired')")})
        },'Create_event'),
        Mark_unknown:server('Uncertain','Create_event')
    };
    dispatch.Mark_unknown.runAfter = after('Create_event',['Failed','TimedOut']);
    const handoff = {
        Candidate_attendee:attendee('CandidateAddress'),
        Ta_attendee:attendee('TaAddress','Candidate_attendee'),
        Room_attendee:attendee('RoomAddress','Ta_attendee',true),
        Base_event:{type:'Compose',inputs:event,runAfter:after('Room_attendee'),runtimeConfiguration:secure},
        Event_body:{type:'Compose',inputs:"@if("+onsite+",outputs('Base_event'),setProperty(setProperty(outputs('Base_event'),'isOnlineMeeting',true),'onlineMeetingProvider','teamsForBusiness'))",
            runAfter:after('Base_event'),runtimeConfiguration:secure},
        Dispatch_only_while_fresh:gate("@and(equals(false,true),"+fresh+",greater(ticks("+start+"),ticks(utcNow())))",dispatch,'Event_body')
    };
    const confirmedClaim = "@and(equals(body('Claim')?['State'],'DispatchOnce'),equals(toLower(body('Claim')?['OperationId']),toLower("+operation+")),equals(toLower(body('Claim')?['Organizer']),toLower(json(string(body('Read_organizer')))?['mail'])),equals(toLower(body('Claim')?['TaAddress']),toLower(body('Get_TA_by_ID')?['os_sr_ta_eml'])),not(empty(body('Claim')?['CandidateAddress'])),if("+onsite+",equals(toLower(body('Claim')?['RoomAddress']),toLower(body('Get_Room_by_ID')?['os_sr_loc_rmeml'])),empty(body('Claim')?['RoomAddress'])))";
    // Fail closed for Online before acquiring a claim if this calendar cannot host Teams.
    const calendar = graph('GET','/v1.0/me/calendar?$select=allowedOnlineMeetingProviders',null);
    const booking = {
        Containing_window:{type:'Query',inputs:{from:'@'+result+"?['commonFreeWindows']",
            where:"@and(lessOrEquals(ticks(item()?['startUtc']),ticks("+start+")),greaterOrEquals(ticks(item()?['endUtc']),ticks("+end+")))"},runAfter:{}},
        Online_calendar:gate('@not('+onsite+')',{Read_calendar_capability:calendar},'Containing_window'),
        Fresh_selection:gate("@and("+valid.slice(1)+",if("+onsite+",true,contains(coalesce(json(string(body('Read_calendar_capability')))?['allowedOnlineMeetingProviders'],json('[]')),'teamsForBusiness')))",{
            Before_claim:status('ReconciliationRequired'),
            Claim:server('Claim','Before_claim'),
            Dispatch_once:gate(confirmedClaim,handoff,'Claim')
        },'Online_calendar')
    };
    root.Book_if_available = gate("@and(empty(variables('resultOverrideJson')),not(empty(variables('resultJson'))))",
        booking,'Try_request');
    const lookup = graph('GET', "@concat('/v1.0/me/calendarView?startDateTime=',uriComponent("+start+"),'&endDateTime=',uriComponent("+end+"),'&$select=id,transactionId,isCancelled')", 'Pending_lookup');
    const hint = "@first(body('Matching_transaction'))?['id']";
    root.Reconcile_only = gate("@and(equals(variables('bookingState'),'LookupRequired'),equals("+command+",'Reconcile'))",{
        Pending_lookup:status('ReconciliationRequired'),
        Read_calendar:lookup,
        Matching_transaction:{type:'Query',inputs:{from:"@json(string(body('Read_calendar')))?['value']",
            where:"@and(equals(toLower(coalesce(item()?['transactionId'],'')),toLower("+operation+")),equals(item()?['isCancelled'],false),not(empty(item()?['id'])))"},
            runtimeConfiguration:secure,runAfter:after('Read_calendar')},
        Unique_match:gate("@and(empty(json(string(body('Read_calendar')))?['@odata.nextLink']),equals(length(body('Matching_transaction')),1))",{
            Observe_again:server('Observe',null,hint),
            May_finish:gate("@and(equals(body('Observe_again')?['State'],'Verified'),equals(toLower(body('Observe_again')?['OperationId']),toLower("+operation+")))",{
                Finish_again:server('Complete',null,hint),
                Recovered:gate("@and(equals(body('Finish_again')?['State'],'Confirmed'),equals(toLower(body('Finish_again')?['OperationId']),toLower("+operation+")))",{
                    Set_recovered:status('Confirmed')
                },'Finish_again')
            },'Observe_again',{
                Already_completed:gate("@and(equals(body('Observe_again')?['State'],'Confirmed'),equals(toLower(body('Observe_again')?['OperationId']),toLower("+operation+")))",{Replayed:status('Confirmed')},null,{
                    Still_pending:status("@if(equals(body('Observe_again')?['State'],'RoomPending'),'RoomPending','ReconciliationRequired')")
                })
            })
        },'Matching_transaction')
    },'Book_if_available');
    const reply = root.Respond_with_complete_result_json_text;
    reply.runAfter.Reconcile_only = ['Succeeded','Skipped','Failed','TimedOut'];
    reply.inputs.body.resulttext = "@variables('bookingState')";
    return d;
}
module.exports = build;
if (require.main === module) console.log(JSON.stringify(build(),null,2));
