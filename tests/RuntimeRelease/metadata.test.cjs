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
