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
        ({api,source:'Invoker',binding:null})),
    action:{uniqueName:'os_sr_flowbook',binding:'Global',isFunction:false,isPrivate:false,
        allowedCustomProcessingStepType:'None',plugin:'os_sr_cact.FlowBookingPlugin',
        inputs:{Command:'String',OperationId:'Guid',CandidateId:'Guid',TaId:'Guid',Room:'String',
            Mode:'String',StartUtc:'DateTime',EndUtc:'DateTime',EventId:'String'},
        optional:['Room','EventId'],
        outputs:{State:'String',OperationId:'Guid',Organizer:'String',CandidateAddress:'String',
            TaAddress:'String',RoomAddress:'String'}},
    tables, relationships, activation:false, referenceFences:['os_sr_cand','os_sr_lgcar','os_sr_ta','os_sr_loc'].map(table =>
        ({table,column:table+'_bkfenc',type:'String',maxLength:36,required:false})),
    location:{column:'os_sr_intv_loc',proposedRequiredLevel:'None',serverRequired:['manual','onsite']}
};
metadata.registrations = [{message:metadata.action.uniqueName,handler:metadata.action.plugin}];
module.exports = metadata;
if (require.main === module) console.log(JSON.stringify(metadata,null,2));
