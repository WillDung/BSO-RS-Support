'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const def = require('../../automation/Round1Booking/build.cjs')();
const metadata = require('../../automation/Round1Booking/metadata.cjs');
const a = new Map();
function walk(actions,depth=1) {
    for (const [name,v] of Object.entries(actions || {})) {
        assert(!a.has(name),name);
        assert(depth<=8,name);
        for (const prior of Object.keys(v.runAfter || {})) assert(Object.hasOwn(actions,prior),name+' after '+prior);
        a.set(name,v);
        walk(v.actions,depth+1);
        walk(v.else?.actions,depth+1);
    }
}
test('action dependencies, secure invoker binding, disabled gates',()=>{
    walk(def.actions);
    for (const [,name] of JSON.stringify(def).matchAll(/(?:outputs|body|actions|items)\('([^']+)'\)/g))
        assert(a.has(name),name);
    assert.deepEqual(def.parameters.approvedBsoUserIds.defaultValue,[]);
    assert.match(a.get('Runtime_enabled_gate').expression,/equals\(false, true\)/);
    assert.match(a.get('Same_caller').expression,/azureactivedirectoryobjectid/);
    assert.match(a.get('Dispatch_only_while_fresh').expression,/equals\(false,true\).*expiresAtUtc/);
    for (const v of a.values()) if (v.inputs?.host && v.inputs.host.connectionName !== 'booking_writer')
        assert(metadata.connections.some(c=>!c.binding && c.source==='Invoker' && c.api===v.inputs.host.connectionName));
});
test('only a fresh exact selection and single-use claim can reach the event POST',()=>{
    const fresh=a.get('Fresh_selection');
    assert.match(fresh.expression,/Book.*expiresAtUtc.*Available.*Containing_window/);
    assert.match(a.get('Containing_window').inputs.where,/lessOrEquals.*greaterOrEquals/);
    assert.equal(fresh.actions.Claim.inputs.parameters['item/Command'],'Claim');
    assert.match(fresh.actions.Dispatch_once.expression,/DispatchOnce.*OperationId.*Organizer.*TaAddress.*RoomAddress/);
    const posts=[...a.values()].filter(v=>v.inputs?.parameters?.['request/url']==='/v1.0/me/events');
    assert.deepEqual(posts,[fresh.actions.Dispatch_once.actions.Dispatch_only_while_fresh.actions.Create_event]);
    assert.equal(posts[0].inputs.parameters['request/method'],'POST');
    assert.equal(posts[0].inputs.retryPolicy.type,'none');
    assert.match(a.get('Base_event').inputs.transactionId,/requestId/);
    assert.match(a.get('Event_body').inputs,/onsite.*teamsForBusiness/);
    assert.equal(a.get('Room_attendee').inputs.type,'resource');
    for(const role of ['Candidate','Ta']) assert.equal(a.get(role+'_attendee').inputs.type,'required');
    assert.match(a.get('Base_event').inputs.attendees,/Room_attendee'\)\),createArray\(outputs\('Candidate_attendee'\),outputs\('Ta_attendee'\)\)\)$/);
});
test('uncertain or pending outcomes have readback only, verified completion',()=>{
    assert.deepEqual(a.get('Mark_unknown').runAfter.Create_event,['Failed','TimedOut']);
    assert.doesNotMatch(JSON.stringify(a.get('Reconcile_only')),/Create_event|DispatchOnce|"request\/method":"POST"/);
    assert.match(a.get('Unique_match').expression,/nextLink.*Matching_transaction/);
    assert.match(a.get('Matching_transaction').inputs.where,/transactionId.*isCancelled/);
    for(const name of ['Verified','May_finish']) assert.match(a.get(name).expression,/Verified/);
    for(const name of ['Finished','Recovered']) assert.match(a.get(name).expression,/Confirmed.*OperationId/);
});
test('minimal proposal matches commands and contains no worker tables',()=>{
    assert.equal(metadata.deployable,false);
    assert.deepEqual(metadata.tables.map(t=>t.logicalName),['os_sr_intv','os_sr_bkrs','os_sr_bklk']);
    assert.equal(metadata.tables.flatMap(t=>t.keys).length,3);
    assert(metadata.tables[0].columns.every(c=>c && !c.required));
    for (const v of a.values()) if(v.inputs?.host?.operationId==='PerformUnboundAction'){
        const params=v.inputs.parameters;
        assert.equal(params.actionName,metadata.action.uniqueName);
        for(const field in metadata.action.inputs)
            assert(metadata.action.optional.includes(field)||Object.hasOwn(params,'item/'+field));
    }
});
test('Confirm retains the original selection for recovery and cannot patch status',()=>{
    const fx = name=>fs.readFileSync(__dirname+'/../../solutions/CandidateConsole/CustomPageSource/BookingConfirm.'+name+'.fx','utf8');
    const source=fx('OnSelect');
    for(const s of [source,fx('DisplayMode')]) assert.match(s,/bookingEnabled: false/);
    assert.doesNotMatch(source,/Patch\(|os_sr_cact|SendEmail/);
    assert.match(source,/If\(!varBookingPending,\s+Set\(varSaveCorrelation, GUID\(\)\)/);
    assert.match(source,/ATSuggRound1Booking.Run\(varBookingAttempt.payload/);
    assert.deepEqual(def.triggers.manual.inputs.schema.required,['text','text_1','text_2','text_3']);
});

test('connector bodies, Teams capability and correlated recovery',()=>{
    assert.match(a.get('Online_calendar').expression,/not.*onsite/);
    assert.equal(a.get('Read_calendar_capability').inputs.parameters['request/url'],
        '/v1.0/me/calendar?$select=allowedOnlineMeetingProviders');
    assert.match(a.get('Fresh_selection').expression,/allowedOnlineMeetingProviders.*teamsForBusiness/);
    assert.match(a.get('Has_event_id').expression,/json\(string\(body\('Create_event'\).*transactionId/);
    for(const gate of ['Verified','May_finish','Already_completed'])
        assert.match(a.get(gate).expression,/OperationId.*requestId/);
    assert.equal(a.get('Create_event').inputs.parameters['request/headers']['Content-Type'],'application/json');
    assert.match(a.get('Matching_transaction').inputs.from,/json\(string\(body\('Read_calendar'\)/);
});
test('only the embedded evidence writer publishes protected evidence and invokers consume IDs',()=>{
    const writer=metadata.connections.find(c=>c.alias==='booking_writer');
    assert(writer.requiresSeparateApproval && !writer.binding && writer.source==='Embedded');
    assert.equal(metadata.connections.filter(c=>c.source==='Embedded').length,1);
    assert(!JSON.stringify(def.triggers).includes(writer.alias));
    assert.match(metadata.deploymentSetting.format,/trusted-admin.*entra-objectid/);
    const writes=[...a.values()].filter(v=>v.inputs?.host?.connectionName===writer.alias);
    assert.equal(writes.length,5);
    for(const v of writes){
        assert.equal(v.inputs.host.operationId,'CreateRecord');
        assert.equal(v.inputs.parameters.entityName,'os_sr_bkevs');
        assert.deepEqual(Object.keys(v.inputs.parameters).sort(),['entityName','item/os_sr_bkev_data','item/os_sr_bkev_nm']);
        assert.match(v.inputs.parameters['item/os_sr_bkev_data'],/^@string\(outputs\('Evidence_/);
        assert.equal(v.inputs.retryPolicy.type,'none');
        assert.deepEqual(v.runtimeConfiguration.secureData.properties,['inputs','outputs']);
    }
    for(const name of ['Claim','Observe','Complete','Observe_again','Finish_again']){
        const v=a.get(name);
        assert.equal(v.inputs.host.connectionName,'shared_commondataserviceforapps');
        const [source]=Object.keys(v.runAfter);
        assert(writes.includes(a.get(source)));
        assert.equal(v.inputs.parameters['item/EvidenceId'],"@body('"+source+"')?['os_sr_bkevid']");
    }
    for (const suffix of ['','_again']){
        const get=a.get('Read_exact'+suffix);
        assert.equal(get.inputs.parameters['request/method'],'GET');
        assert.match(get.inputs.parameters['request/url'],/uriComponent.*transactionId.*attendees.*onlineMeeting/);
        for(const phase of ['Observe','Complete']){
            const proof=a.get('Evidence_'+phase+suffix).inputs;
            assert.match(proof.Transaction,/Read_exact.*transactionId/);
            assert.match(proof.Teams,/teamsForBusiness.*joinUrl/);
            assert.match(proof.RoomAccepted,/Resource.*accepted/);
            assert.match(proof.CheckedUtc,/Before_read/);
        }
    }
    assert.equal(metadata.deploymentSetting.create,false);
    assert.equal(metadata.careerRelationship.lookup,'os_sr_cand_lgcar');
    assert.equal(metadata.referenceFences.length,4);
});
