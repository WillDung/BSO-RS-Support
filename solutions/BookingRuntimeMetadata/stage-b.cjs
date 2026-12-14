'use strict';
// Offline proposal only. Do not infer a binding from a constructor flag.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const plan = require('./plan.cjs');
const proposal = require('../../docs/P0_RUNTIME_SCHEMA_PROPOSAL.json');

const choices = {
    os_sr_intv_mod: {Online: 100064000, Offline: 100064001},
    os_sr_intv_bkst: {
        Requested: 100064010, ProviderAttemptStarted: 100064011, ExternalCreated: 100064012,
        Confirmed: 100064013, Failed: 100064014, Indeterminate: 100064015, ReconciliationRequired: 100064016
    },
    os_sr_bkw_stat: {
        Requested: 100064020, Leased: 100064021, Claimed: 100064022, ExternalCreated: 100064023,
        Indeterminate: 100064024, Confirmed: 100064025, Failed: 100064026
    }
};
const handlers = [
    {
        message: 'os_sr_bkapi', handler: 'os_sr_avqg.BookingRuntime.CandidateBookingApiPlugin',
        methods: ['getCapability', 'submit', 'getStatus', 'revoke'],
        required: {Method: 'String', CandidateId: 'Guid'},
        optional: {OperationId: 'Guid', ExpectedCandidateRowVersion: 'String', CapabilityToken: 'String',
            Mode: 'String', SelectedStartUtc: 'DateTime', SelectedEndUtc: 'DateTime'},
        outputs: {ContractVersion: 'Integer', CandidateId: 'Guid', Enabled: 'Boolean',
            ExpectedCandidateRowVersion: 'String', CapabilityToken: 'String', ExpiresAtUtc: 'String',
            AllowedModes: 'StringArray', OperationId: 'Guid', State: 'String',
            CandidateTransitionCommitted: 'Boolean', Code: 'String', EventId: 'String',
            SelectedStartUtc: 'String', SelectedEndUtc: 'String'}
    },
    {
        message: 'os_sr_bkcmd', handler: 'os_sr_cact.BookingRuntime.CandidateBookingCommandPlugin',
        methods: ['Begin', 'Verify'],
        required: {Command: 'String', OperationId: 'Guid', CandidateId: 'Guid', CandidateRowVersion: 'String',
            ExpectedStatus: 'Integer', Mode: 'String', StartUtc: 'DateTime', EndUtc: 'DateTime'},
        optional: {}, outputs: {ScheduleId: 'Guid', Replay: 'Boolean', Committed: 'Boolean'}
    }
];

function stage(inventory) {
    const {deployable, review, blockers, bindings} = plan(inventory);
    assert.equal(deployable, false);
    assert.equal(inventory?.tables.find(t => t.logicalName === 'os_sr_intv')?.ownership, 'UserOwned');
    assert.deepEqual(review.map(t => [t.action, t.columns.length, t.keys.length]),
        [['extend',12,1], ['add',11,2], ['add',21,1], ['add',3,1], ['add',14,1], ['add',7,0]]);
    assert.ok(blockers.every(b => b.endsWith('approved Choice integers') || b.endsWith('resolve UTC storage behavior')));
    const ids = Object.values(choices).flatMap(Object.values);
    assert.equal(new Set(ids).size, ids.length);
    const relationships = describeTables(review);
    return {solution: 'os_sr_bso_rs_support', app: 'srapp', deployable, activation: false,
        status: 'PROPOSAL_REQUIRES_APPROVAL_AND_TARGET_READBACK', tables: review, relationships,
        registrations: handlers.map(h => ({...h, private: true, function: false, binding: 'Global',
            mode: 'Synchronous', stage: 30, register: false})), bindings,
        prerequisites: ['Read back choice integers, UTC round trips, relationship and BigInt support',
            'Verify ApplicationRequired Location with Online and no room before allowing Online',
            'Quiesce competing writes, reconcile active and uncertain claims, then seed unique lock rows',
            'Require transactional enrollment and prove both race orders before dispatch'],
        lockFormats: ['CAND-{candidate:D}-R01','TA-{ta:D}','ROOM-{room:D}']};
}

function describeTables(review) {
    const relationships = [];
    for (const table of review) {
        const name = table.logicalName;
        const shared = name === 'os_sr_intv';
        table.displayName = proposal.tables.find(t => t.logicalName === name).displayName;
        table.ownership = shared ? 'UserOwned' : 'OrganizationOwned';
        table.audit = shared ? 'preserve' : 'enable';
        table.optimisticConcurrency = true;
        for (const field of table.columns) {
            const column = field.logicalName;
            if (field.type === 'Choice') {
                assert.deepEqual(Object.keys(choices[column]), field.values);
                field.proposedLocalOptions = choices[column];
            }
            if (field.type === 'DateTime') {
                field.behavior = 'UserLocal';
                field.format = 'DateAndTime';
                field.wire = 'UTC';
            }
            const target = /^Lookup\((\w+)\)$/.exec(field.type);
            if (target) relationships.push({schemaName: column + '_rel', from: name, lookup: column,
                to: target[1], delete: 'Restrict', cascade: 'NoCascade'});
        }
        for (const key of table.keys) {
            assert.ok(key.columns.every(c => table.columns.some(f => f.logicalName === c)));
            key.requiredState = 'Active';
        }
    }
    return relationships;
}

module.exports = stage;
module.exports.describeTables = describeTables;
if (require.main === module) console.log(JSON.stringify(stage(JSON.parse(fs.readFileSync(process.argv[2], 'utf8'))), null, 2));
