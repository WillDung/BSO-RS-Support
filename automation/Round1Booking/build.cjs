'use strict';
// Build one Power Apps V2 definition. Inline the accepted minute-exact reader;
// never call or modify the published advisory Flow or reuse its owner connection.
const fs = require('node:fs');
const writer = require('./metadata.cjs').connections.filter(c=>c.source==='Embedded');
if (writer.length !== 1 || writer[0].alias !== 'booking_writer' ||
    writer[0].api !== 'shared_commondataserviceforapps' || writer[0].binding)
    throw Error('Expected one unbound evidence writer alias');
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
    args['item/EvidenceId'] = "@body('"+previous+"')?['os_sr_bkevid']";
    if (event) args['item/EventId'] = event;
    return connector('shared_commondataserviceforapps','PerformUnboundAction',args,previous);
}
const graph = (method,url,previous,body) => connector('shared_webcontents','InvokeHttp',
    {'request/method':method,'request/url':url,...(body ? {'request/body':body,'request/headers':{'Content-Type':'application/json'}} : {})},previous);
// Provider evidence originates from protected action outputs, never a Power Apps document.
const graphBody = name => "json(string(body('"+name+"')))";
const compose = (inputs,previous) => ({type:'Compose',inputs,runAfter:after(previous),runtimeConfiguration:secure});
const version = name => "@string(body('"+name+"')?['versionnumber'])";
const me = graphBody('Read_organizer');
function publish(command, previous, suffix='') {
    const claim = command === 'Claim';
    const data = {
        Command:command, ActorId:"@first(body('Get_invoker_systemuser')?['value'])?['systemuserid']",
        OrganizationId:"@parameters('bookingOrganization')", OperationId:'@'+operation,
        CandidateId:'@'+req+"?['candidateId']", TaId:'@'+req+"?['taId']",
        RoomId:"@if("+onsite+","+req+"?['locationId'],'00000000-0000-0000-0000-000000000000')",
        CareerId:"@body('Get_Career')?['os_sr_lgcarid']",
        StartUtc:'@'+start, EndUtc:'@'+end, Organizer:'@'+me+"?['mail']", OrganizerObjectId:'@'+me+"?['id']",
        CandidateVersion:version('Get_Candidate_by_ID'), TaVersion:version('Get_TA_by_ID'),
        RoomVersion:version('Get_Room_by_ID'), CareerVersion:version('Get_Career'),
        CheckedUtc:claim?"@outputs('Before_availability')":"@outputs('Before_read"+suffix+"')",
        Matches:claim?0:"@length(body('"+(suffix?'Matching_transaction':'Created_matches')+"'))",
        TaFree:claim?"@equals(json(variables('resultJson'))?['state'],'Available')":false,
        RoomFree:claim?"@and("+onsite+",equals(length(body('Containing_window')),1))":false
    };
    if (!claim) {
        const e=graphBody('Read_exact'+suffix);
        const address = name => "first(body('"+name+suffix+"'))?['emailAddress']?['address']";
        const time = key => "@if(equals("+e+"?['"+key+"']?['timeZone'],'UTC'),concat("+e+"?['"+key+"']?['dateTime'],'Z'),'')";
        Object.assign(data,{
            EventId:'@'+e+"?['id']", Transaction:'@'+e+"?['transactionId']",
            IsOrganizer:'@'+e+"?['isOrganizer']", Cancelled:'@'+e+"?['isCancelled']",
            EventOrganizer:'@'+e+"?['organizer']?['emailAddress']?['address']",
            EventStartUtc:time('start'), EventEndUtc:time('end'),
            AttendeeCount:"@length("+e+"?['attendees'])",
            RequiredCandidate:'@'+address('Other_required'), RequiredTa:'@'+address('Required_ta'),
            Resource:"@if("+onsite+","+address('Resource')+",'')",
            RoomAccepted:"@if("+onsite+",equals(first(body('Resource"+suffix+"'))?['status']?['response'],'accepted'),false)",
            Online:'@'+e+"?['isOnlineMeeting']",
            Teams:"@and(equals("+e+"?['onlineMeetingProvider'],'teamsForBusiness'),startsWith(coalesce("+e+"?['onlineMeeting']?['joinUrl'],''),'https://'))"
        });
    }
    const name = 'Evidence_'+command+suffix;
    const write = connector('shared_commondataserviceforapps','CreateRecord',{
        entityName:'os_sr_bkevs','item/os_sr_bkev_nm':'@'+operation,
        'item/os_sr_bkev_data':"@string(outputs('"+name+"'))"
    },name);
    // The embedded writer never supplies Graph identity or a business command.
    // Dataverse owns the internal Prefer header. Only the returned row ID crosses into Core.
    write.inputs.host.connectionName=writer[0].alias;
    return {[name]:compose(data,previous),['Write_'+command+suffix]:write};
}
function readback(id, suffix) {
    const read='Read_exact'+suffix;
    const e=graphBody(read);
    const role = "item()?['type']";
    const ta = "equals(toLower(item()?['emailAddress']?['address']),toLower(body('Get_TA_by_ID')?['os_sr_ta_eml']))";
    const filter = where => ({type:'Query', inputs:{from:'@'+e+"?['attendees']",where:'@'+where},
        runtimeConfiguration:secure,runAfter:after(read)});
    const actions = {
        ['Before_read'+suffix]:compose('@utcNow()'),
        [read]:graph('GET',"@concat('/v1.0/me/events/',uriComponent("+id.slice(1)+"),'?$select=id,transactionId,subject,isOrganizer,organizer,isCancelled,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting')",'Before_read'+suffix),
        ['Required_ta'+suffix]:filter("and(equals("+role+",'required'),"+ta+")"),
        ['Other_required'+suffix]:filter("and(equals("+role+",'required'),not("+ta+"))"),
        ['Resource'+suffix]:filter("equals("+role+",'resource')"),
        ...publish('Observe',null,suffix)
    };
    actions['Evidence_Observe'+suffix].runAfter = Object.assign({},...['Required_ta','Other_required','Resource'].map(n=>after(n+suffix)));
    return actions;
}
function build() {
    const d = JSON.parse(bridge);
    d.parameters.bookingOrganization = {type:'String',defaultValue:''};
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
        Same_caller:gate("@and(equals(toLower(triggerOutputs()?['headers']?['x-ms-user-id']),toLower("+me+"?['id'])),equals(toLower(triggerOutputs()?['headers']?['x-ms-user-email']),toLower("+me+"?['mail'])),not(empty(json(string(body('Read_organizer')))?['mail'])), equals(toLower(json(string(body('Read_organizer')))?['id']), toLower(first(body('Get_invoker_systemuser')?['value'])?['azureactivedirectoryobjectid'])))",
            chain,'Read_organizer',{Organizer_refused:structuredClone(caller.else.actions.Set_caller_unauthorized_result_override)})
    };
    const command = "triggerBody()?['text_3']";
    // Recovery cannot enter the create branch, even when the original window is still free.
    const same = caller.actions.Same_caller;
    const validation=chain.Validate_caller_scoped_references;
    delete chain.Validate_caller_scoped_references;
    validation.runAfter={};
    chain.Get_Candidate_by_ID.inputs.parameters.$select+=',versionnumber,_os_sr_cand_lgcar_value';
    chain.Get_TA_by_ID.inputs.parameters.$select+=',versionnumber';
    chain.Get_Room_by_ID_when_onsite.actions.Get_Room_by_ID.inputs.parameters.$select+=',versionnumber';
    same.actions = {...chain,Get_Career:connector('shared_commondataserviceforapps','GetItem',{
        entityName:'os_sr_lgcars',recordId:"@body('Get_Candidate_by_ID')?['_os_sr_cand_lgcar_value']",
        '$select':'os_sr_lgcarid,versionnumber'
    },'Get_Room_by_ID_when_onsite'),
    Before_availability:compose('@utcNow()','Get_Career'),
    New_attempt:gate("@equals("+command+",'Book')",{Validate_caller_scoped_references:validation},'Before_availability',{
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
    const checkpoint = server('Observe','Write_Observe',"@json(string(body('Create_event')))?['id']");
    const finish = server('Complete','Write_Complete',"@json(string(body('Create_event')))?['id']");
    const calendarView = previous => graph('GET', "@concat('/v1.0/me/calendarView?startDateTime=',uriComponent("+start+"),'&endDateTime=',uriComponent("+end+"),'&$select=id,transactionId,isCancelled')",previous);
    const matches = name => ({type:'Query',inputs:{from:'@'+graphBody(name)+"?['value']",
        where:"@and(equals(toLower(coalesce(item()?['transactionId'],'')),toLower("+operation+")),equals(item()?['isCancelled'],false),not(empty(item()?['id'])))"},
        runtimeConfiguration:secure,runAfter:after(name)});
    const dispatch = {
        Create_event:create,
        Check_created:calendarView('Create_event'),
        Created_matches:matches('Check_created'),
        Has_event_id:gate("@and(empty("+graphBody('Check_created')+"?['@odata.nextLink']),equals(length(body('Created_matches')),1),equals(first(body('Created_matches'))?['id'],"+graphBody('Create_event')+"?['id']),not(empty(json(string(body('Create_event')))?['id'])),equals(toLower(coalesce(json(string(body('Create_event')))?['transactionId'],'')),toLower("+operation+")))",{
            ...readback("@json(string(body('Create_event')))?['id']",''),
            Observe:checkpoint,
            Verified:gate("@and(equals(body('Observe')?['State'],'Verified'),equals(toLower(body('Observe')?['OperationId']),toLower("+operation+")))",{
                ...publish('Complete',null),
                Complete:finish,
                Finished:gate("@and(equals(body('Complete')?['State'],'Confirmed'),equals(toLower(body('Complete')?['OperationId']),toLower("+operation+")))",{
                    Confirmed:status('Confirmed')
                },'Complete')
            },'Observe',{Pending_resource:status("@if(equals(body('Observe')?['State'],'RoomPending'),'RoomPending','ReconciliationRequired')")})
        },'Created_matches'),
        Mark_unknown:status('ReconciliationRequired','Create_event')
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
            ...publish('Claim','Before_claim'),
            Claim:server('Claim','Write_Claim'),
            Dispatch_once:gate(confirmedClaim,handoff,'Claim')
        },'Online_calendar')
    };
    root.Book_if_available = gate("@and(empty(variables('resultOverrideJson')),not(empty(variables('resultJson'))))",
        booking,'Try_request');
    const lookup = calendarView('Pending_lookup');
    const hint = "@first(body('Matching_transaction'))?['id']";
    root.Reconcile_only = gate("@and(equals(variables('bookingState'),'LookupRequired'),equals("+command+",'Reconcile'))",{
        Pending_lookup:status('ReconciliationRequired'),
        Read_calendar:lookup,
        Matching_transaction:matches('Read_calendar'),
        Unique_match:gate("@and(empty(json(string(body('Read_calendar')))?['@odata.nextLink']),equals(length(body('Matching_transaction')),1))",{
            ...readback(hint,'_again'),
            Observe_again:server('Observe','Write_Observe_again',hint),
            May_finish:gate("@and(equals(body('Observe_again')?['State'],'Verified'),equals(toLower(body('Observe_again')?['OperationId']),toLower("+operation+")))",{
                ...publish('Complete',null,'_again'),
                Finish_again:server('Complete','Write_Complete_again',hint),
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
