'use strict';
// Comparison input only. Do not synthesize target IDs, choice values or exports.
const plan = require('../../solutions/BookingRuntimeMetadata/plan.cjs');
const proposal = require('../../docs/P0_RUNTIME_SCHEMA_PROPOSAL.json');
const tables = plan().review.filter(t => ['os_sr_intv','os_sr_bkrs','os_sr_bklk'].includes(t.logicalName));
const interview = tables.find(t => t.logicalName === 'os_sr_intv');
interview.columns.push(proposal.tables.flatMap(t => t.columns).find(c => c.logicalName === 'os_sr_intv_orgeml'));
const relationships = require('../../solutions/BookingRuntimeMetadata/stage-b.cjs').describeTables(tables);
for (const t of tables) t.action = t === interview ? 'extend' : 'add';
const metadata = {
    deployable:false, enabled:false, solution:'os_sr_bso_rs_support', flow:'ATSuggRound1Booking',
    connections:['shared_webcontents','shared_commondataserviceforapps'].map(api =>
        ({api,source:'Invoker',binding:null})).concat({
            api:'shared_commondataserviceforapps',alias:'booking_writer',source:'Embedded',binding:null,
            only:'CreateRecord os_sr_bkev',requiresSeparateApproval:true}),
    deploymentSetting:{schemaName:'os_sr_flowcfg',type:'String',defaultValue:null,
        format:'v1|<organization-guid>|disabled or v2|<organization-guid>|<enrolled or booking>|<writer-systemuserid> or '+
            'v3|<organization-guid>|<enrolled or booking>|<writer-systemuserid>|trusted-admin|<writer-entra-objectid>',create:false},
    evidence:{table:'os_sr_bkev',maxAgeSeconds:300,optimisticConcurrency:true,
        writer:'dedicated or explicitly pinned trusted admin',adminPolicySlot:'secondActor',caller:'none',consumer:'Core transaction'},
    action:{uniqueName:'os_sr_flowbook',binding:'Global',isFunction:false,isPrivate:false,
        allowedCustomProcessingStepType:'None',plugin:'os_sr_cact.FlowBookingPlugin',
        inputs:{EvidenceId:'Guid',Command:'String',OperationId:'Guid',CandidateId:'Guid',TaId:'Guid',Room:'String',
            Mode:'String',StartUtc:'DateTime',EndUtc:'DateTime',EventId:'String'},
        optional:['Room','EventId'],
        outputs:{State:'String',OperationId:'Guid',Organizer:'String',CandidateAddress:'String',
            TaAddress:'String',RoomAddress:'String'}},
    tables, relationships, activation:false, referenceFences:['os_sr_cand','os_sr_lgcar','os_sr_ta','os_sr_loc'].map(table =>
        ({table,column:table+'_bkfenc',type:'String',maxLength:36,required:false})),
    location:{column:'os_sr_intv_loc',proposedRequiredLevel:'None',serverRequired:['manual','onsite']}
};
// Keep the original 37 columns and three keys separate from the conditional additions.
const text = (logicalName,maxLength,required=true) => ({logicalName,type:'String',maxLength,required});
metadata.additions = [
    {logicalName:'os_sr_bkev',displayName:'Booking evidence',action:'add',columns:[
        text('os_sr_bkev_nm',36),{logicalName:'os_sr_bkev_data',type:'Memo',maxLength:8192,required:false}],keys:[]},
    {logicalName:'os_sr_lgcar',displayName:'LEGO Career',action:'addIfAbsent',columns:[
        text('os_sr_lgcar_ttl',200),text('os_sr_lgcar_extid',100),text('os_sr_lgcar_ctry',2),
        {...text('os_sr_lgcar_url',2000),type:'Url'}],
        keys:[{logicalName:'os_sr_lgcar_ak_extid',columns:['os_sr_lgcar_extid']}]},
    {logicalName:'os_sr_cand',action:'extend',columns:[
        {logicalName:'os_sr_cand_lgcar',type:'Lookup(os_sr_lgcar)',required:false}],keys:[]}
];
metadata.careerRelationship = {schemaName:'os_sr_lgcar_cand',from:'os_sr_cand',lookup:'os_sr_cand_lgcar',
    to:'os_sr_lgcar',delete:'Restrict',cascade:'NoCascade'};
metadata.registrations = [{message:metadata.action.uniqueName,handler:metadata.action.plugin}];
module.exports = metadata;
if (require.main === module) console.log(JSON.stringify(metadata,null,2));
