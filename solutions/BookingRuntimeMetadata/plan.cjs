'use strict';
// Offline only. A reviewed inventory uses the proposal's logical names, type,
// behavior, maxLength and required fields, plus key.active and table.optimisticConcurrency.
// Omit the inventory to list dependencies without inferring what exists in a tenant.
const fs = require('node:fs');
const proposal = require('../../docs/P0_RUNTIME_SCHEMA_PROPOSAL.json');

const tables = ['os_sr_intv', 'os_sr_bkgr', 'os_sr_bkrs', 'os_sr_bklk', 'os_sr_bkw', 'os_sr_bke'];
const intent = new Set('mod bkst idem evt err lsync bkat bkhsh cvrv careid scop'.split(' ')
    .map(name => 'os_sr_intv_' + name));

function index(rows) {
    if (!Array.isArray(rows)) throw Error('Incomplete inventory');
    const result = new Map();
    for (const row of rows) {
        if (!row?.logicalName || result.has(row.logicalName)) throw Error('Ambiguous component');
        result.set(row.logicalName, row);
    }
    return result;
}

function plan(inventory) {
    const source = index(proposal.tables);
    const actual = inventory === undefined ? null : index(inventory.tables);
    if (actual && !actual.has('os_sr_intv')) throw Error('Existing Interview table required');
    const review = [], blockers = [];
    if (!actual) blockers.push('Reviewed target inventory required');
    for (const name of tables) {
        const table = source.get(name);
        const current = actual?.get(name);
        const fields = current ? index(current.columns) : new Map();
        const keys = current ? index(current.keys) : new Map();
        const shared = name === 'os_sr_intv';
        const columns = table.columns.filter(c => !shared || intent.has(c.logicalName));
        if (shared) {
            if (columns.length !== intent.size) throw Error('Incomplete booking field proposal');
            // Used by ReservationStore for cancellation proof. Keep manual records valid.
            columns.push({logicalName: 'os_sr_intv_xcxat', type: 'DateTime', required: false, behavior: 'UTC'});
        }
        const delta = {logicalName: name, action: !actual ? 'compare' : current ? 'extend' : 'add',
            ownership: table.ownership.value ?? table.ownership, columns: [], keys: []};
        if (current && current.optimisticConcurrency !== true) blockers.push(name + ': verify concurrency');
        for (const column of columns) {
            const {logicalName, type, maxLength, behavior, values} = column;
            const desired = {logicalName, type, maxLength, behavior, values,
                required: shared ? false : column.required};
            const existing = fields.get(logicalName);
            if (type === 'Choice') blockers.push(logicalName + ': approved Choice integers');
            if (behavior === 'UTC') blockers.push(logicalName + ': resolve UTC storage behavior');
            if (!existing) delta.columns.push(desired);
            else if (existing.type !== type || existing.required !== desired.required ||
                (maxLength && !(existing.maxLength >= maxLength)) ||
                (behavior && existing.behavior !== behavior))
                blockers.push(logicalName + ': incompatible or incomplete field definition');
        }
        for (const {logicalName, columns: members} of table.keys) {
            const key = keys.get(logicalName);
            if (!key) delta.keys.push({logicalName, columns: members});
            else if (key.active !== true || JSON.stringify(key.columns) !== JSON.stringify(members))
                blockers.push(logicalName + ': verify active key and exact columns');
        }
        if (delta.columns.length || delta.keys.length) review.push(delta);
    }
    return {deployable: false, review, blockers, bindings: [
        'Approved export, publisher, ownership, lookup relationships, audit and concurrency settings',
        'Private os_sr_bkapi and os_sr_bkcmd signatures, outputs and synchronous registrations',
        'Scope source, actor, role, separate writer, worker, signing key and provider settings',
        'Active keys, existing schedule backfill, lock rows and transaction isolation verification'
    ]};
}

module.exports = plan;
if (require.main === module) {
    const inventory = process.argv[2] && JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
    console.log(JSON.stringify(plan(inventory), null, 2));
}
