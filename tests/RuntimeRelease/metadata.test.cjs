'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const plan = require('../../solutions/BookingRuntimeMetadata/plan.cjs');
const fs = require('node:fs');
const path = require('node:path');

test('scope covers runtime columns without adding unused invitation snapshots', () => {
    const {review, blockers, deployable} = plan();
    assert.equal(deployable, false);
    assert.ok(review.every(t => t.action === 'compare'));
    const names = new Set(review.flatMap(t => [...t.columns, ...t.keys].map(c => c.logicalName)));
    const interview = review.find(t => t.logicalName === 'os_sr_intv');
    assert.ok(interview.columns.every(c => !c.required));
    assert.ok(names.has('os_sr_intv_xcxat'));
    assert.ok(!names.has('os_sr_intv_atsn') && !names.has('os_sr_intv_join'));
    assert.equal(blockers.filter(b => b.includes('Choice integers')).length, 3);
    for (const folder of ['CandidateCore', 'AvailabilityQuery']) {
        const root = path.resolve(__dirname, '../../solutions', folder);
        for (const file of fs.readdirSync(root, {recursive: true}).filter(f => f.endsWith('.cs'))) {
            const source = fs.readFileSync(path.join(root, file), 'utf8');
            for (const field of source.match(/\bos_sr_bk(?:gr|lk|rs|w|e)_[a-z0-9_]+/g) ?? [])
                assert.ok(names.has(field), field);
        }
    }
});

test('existing fields are never recreated or silently altered', () => {
    const current = {logicalName: 'os_sr_intv', columns: [
        {logicalName: 'os_sr_intv_idem', type: 'String', maxLength: 1, required: true}
    ], keys: [{logicalName: 'os_sr_intv_ak_idem', active: false}]};
    const result = plan({tables: [current]});
    const interview = result.review.find(t => t.logicalName === current.logicalName);
    assert.equal(interview.action, 'extend');
    assert.ok(!interview.columns.some(c => c.logicalName === 'os_sr_intv_idem'));
    assert.equal(interview.keys.length, 0);
    assert.ok(result.blockers.some(b => b.includes('incompatible')));
    assert.ok(result.blockers.some(b => b.includes('active key')));
    assert.throws(() => plan({tables: [current, current]}), /Ambiguous/);
    assert.throws(() => plan({tables: []}), /Existing Interview/);
});

test('staged schema covers the command, typed response and exact reservation dependencies', () => {
    const stage = require('../../solutions/BookingRuntimeMetadata/stage-b.cjs');
    const inventory = {tables: [{logicalName: 'os_sr_intv', ownership: 'UserOwned',
        optimisticConcurrency: true, columns: [], keys: []}]};
    const proposed = stage(inventory);
    assert.equal(proposed.activation, false);
    const fields = proposed.tables.flatMap(t => t.columns);
    assert.equal(fields.length, 68);
    assert.equal(proposed.relationships.length, 10);
    assert.equal(new Set(proposed.relationships.map(r => r.schemaName)).size, 10);
    assert.ok(fields.filter(c => c.type === 'DateTime').every(c =>
        c.behavior === 'UserLocal' && c.wire === 'UTC'));
    const approved = new Set(fields.map(c => c.logicalName));
    const legacy = new Set('cand chg end loc nts recat ref res rnd rnts rsn stat strt ta'.split(' ')
        .map(s => 'os_sr_intv_' + s));
    for (const folder of ['CandidateCore', 'AvailabilityQuery']) {
        const root = path.resolve(__dirname, '../../solutions', folder);
        for (const file of fs.readdirSync(root, {recursive: true}).filter(f => f.endsWith('.cs'))) {
            const text = fs.readFileSync(path.join(root, file), 'utf8');
            // The Flow variant is a separate build and has an additional organizer snapshot.
            const flowFields = require('../../automation/Round1Booking/metadata.cjs').tables[0].columns;
            for (const block of text.matchAll(/#if FLOW_BOOKING_SOURCE\b([\s\S]*?)#endif/g))
                for (const column of block[1].match(/\bos_sr_intv_[a-z0-9_]+/g) ?? [])
                    assert.ok(flowFields.some(c => c.logicalName === column) || legacy.has(column), column);
            const original = text.replace(/#if FLOW_BOOKING_SOURCE\b[\s\S]*?#endif/g, '');
            for (const column of original.match(/\bos_sr_intv_[a-z0-9_]+/g) ?? [])
                assert.ok(approved.has(column) || legacy.has(column), column);
        }
    }
    const [api, command] = proposed.registrations;
    assert.ok(proposed.registrations.every(r => r.private && !r.register && r.stage === 30));
    const read = file => fs.readFileSync(path.resolve(__dirname, '../../solutions', file), 'utf8');
    const writer = read('AvailabilityQuery/BookingRuntime/ApiBookingComposition.cs');
    const response = read('AvailabilityQuery/BookingRuntime/ApiBookingHost.cs');
    const names = (source, pattern) => [...new Set([...source.matchAll(pattern)].map(m => m[1]))].sort();
    assert.deepEqual(names(writer, /request\["(\w+)"\] =/g), Object.keys(command.required).sort());
    assert.deepEqual(names(response, /output\["(\w+)"\] =/g), Object.keys(api.outputs).sort());
    assert.deepEqual(command.methods, ['Begin', 'Verify']);
    inventory.tables[0].optimisticConcurrency = false;
    assert.throws(() => stage(inventory));
});
