'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');
const { runFlow } = require('./helpers/AvailabilityFlowHarness.cjs');

const NOW = '2035-02-05T00:00:00Z';
const ids = {
  query: '10000000-0000-0000-0000-000000000001',
  ta: '20000000-0000-0000-0000-000000000002',
  room: '30000000-0000-0000-0000-000000000003',
  other: '40000000-0000-0000-0000-000000000004'
};
const query = {
  os_sr_avqid: ids.query,
  os_sr_avq_corr: ids.query,
  os_sr_avq_cat: NOW,
  os_sr_avq_dead: '2035-02-05T00:10:00Z',
  '@odata.etag': 'W/"1"',
  os_sr_avq_stat: 100000000,
  _os_sr_avq_ta_value: ids.ta,
  os_sr_avq_mod: 100000000,
  os_sr_avq_strt: '2035-02-05T02:00:00Z',
  os_sr_avq_end: '2035-02-05T10:00:00Z',
  os_sr_avq_dur: 30
};
const parameters = {
  'Availability Business Hours (os_sr_avq_bhrs)': JSON.stringify(Object.fromEntries(
    ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday']
      .map(day => [day, { opens: '09:00', closes: '17:00' }]))),
  'Availability Allowed Durations (os_sr_avq_durs)': '30,60',
  'Availability Minimum Lead Time (os_sr_avq_lead)': 60,
  'Availability Maximum Horizon (os_sr_avq_hzn)': 14,
  'Availability Result Expiry (os_sr_avq_exp)': 10,
  'Availability Allowed Email Domains (os_sr_avq_dom)': 'example.invalid',
  'Availability Maximum Candidates (os_sr_avq_maxc)': 20
};

function graphCalendar(scheduleId) {
  return {
    scheduleId,
    availabilityView: '00000000000000000000000000000000',
    scheduleItems: [],
    workingHours: {
      timeZone: { name: 'SE Asia Standard Time' },
      daysOfWeek: ['monday', 'tuesday', 'wednesday', 'thursday', 'friday'],
      startTime: '09:00:00',
      endTime: '17:00:00'
    }
  };
}

async function execute(options = {}) {
  const writes = [];
  const graphCalls = [];
  const reads = [];
  const ta = {
    os_sr_taid: ids.ta,
    statecode: 0,
    os_sr_ta_eml: ' TA@example.invalid '
  };
  const room = {
    os_sr_locid: ids.room,
    statecode: 0,
    os_sr_loc_rmeml: ' room@example.invalid '
  };
  const input = { ...query, ...options.query };
  let graphResponse;
  const result = await runFlow({
    query: input,
    parameters: { ...parameters, ...options.parameters },
    now: options.now || NOW,
    getItem: async (params, name) => {
      reads.push(name);
      if (name === 'Read_query') return options.readQuery
        ? options.readQuery(params, name, input) : input;
      if (options.readReference) return options.readReference(params, name, { ta, room });
      return name.includes('location') ? room : ta;
    },
    graph: async params => {
      graphCalls.push(params);
      if (options.providerError) throw options.providerError;
      const request = JSON.parse(params['request/body']);
      graphResponse = options.graphResponse || {
        value: request.schedules.map(graphCalendar)
      };
      return graphResponse;
    },
    completeQuery: async params => {
      writes.push(params);
      return { ResultCode: 'Applied' };
    }
  });
  return { result, writes, reads, graphCalls, graphResponse };
}

test('stale or uncorrelated Pending requests stop before Graph and result handoff', async () => {
  for (const invalid of [
    { os_sr_avq_corr: null },
    { os_sr_avq_corr: ids.other },
    { '@odata.etag': null },
    { os_sr_avq_dead: NOW },
    { os_sr_avq_dead: '2035-02-04T23:59:59Z' }
  ]) {
    const run = await execute({ query: invalid });
    assert.equal(run.graphCalls.length, 0);
    assert.equal(run.writes.length, 0);
  }
});

test('unreadable or mismatched request read stops before Graph and result handoff', async () => {
  const failedRead = await execute({
    readQuery: async () => { throw new Error('SYNTHETIC_READ_FAILURE'); }
  });
  assert.equal(failedRead.graphCalls.length, 0);
  assert.equal(failedRead.writes.length, 0);

  const mismatchedRead = await execute({
    readQuery: async (_params, _name, input) => ({ ...input, os_sr_avqid: ids.other })
  });
  assert.equal(mismatchedRead.graphCalls.length, 0);
  assert.equal(mismatchedRead.writes.length, 0);
});

test('Online Graph request uses only the authorized TA and passes raw response to the guarded API', async () => {
  const run = await execute();
  assert.equal(run.graphCalls.length, 1);
  assert.equal(run.writes.length, 1);
  const params = run.graphCalls[0];
  assert.equal(params['request/method'], 'POST');
  assert.equal(params['request/url'], '/v1.0/me/calendar/getSchedule');
  const body = JSON.parse(params['request/body']);
  assert.deepEqual(body.schedules, ['ta@example.invalid']);
  assert.deepEqual(body.startTime, {
    dateTime: '2035-02-05T09:00:00',
    timeZone: 'SE Asia Standard Time'
  });
  assert.deepEqual(body.endTime, {
    dateTime: '2035-02-05T17:00:00',
    timeZone: 'SE Asia Standard Time'
  });
  assert.equal(body.availabilityViewInterval, 15);
  const terminal = run.writes[0];
  assert.equal(terminal.actionName, 'os_sr_avq_complete');
  assert.equal(terminal['item/ExpectedRowVersion'], query['@odata.etag']);
  assert.equal(terminal['item/CorrelationId'], ids.query);
  assert.equal(terminal['item/QueryId'], ids.query);
  assert.deepEqual(JSON.parse(terminal['item/ProviderResponse']), run.graphResponse);
  assert.equal(terminal['item/SlotsJson'], '[]',
    'Flow-supplied slots remain empty; only the API can derive slots from Graph evidence.');
  assert.notEqual(terminal['item/TerminalStatus'], 100000001);
});

test('Offline Graph request includes the active TA and Room and no other calendars', async () => {
  const run = await execute({
    query: {
      os_sr_avq_mod: 100000001,
      _os_sr_avq_loc_value: ids.room
    }
  });
  assert.equal(run.graphCalls.length, 1);
  assert.deepEqual(JSON.parse(run.graphCalls[0]['request/body']).schedules,
    ['ta@example.invalid', 'room@example.invalid']);
  assert.deepEqual(run.graphResponse.value.map(calendar => calendar.scheduleId),
    ['ta@example.invalid', 'room@example.invalid']);
});

test('configured 45-minute requests keep the quarter-hour Graph coverage contract', async () => {
  const run = await execute({
    query: { os_sr_avq_dur: 45 },
    parameters: { 'Availability Allowed Durations (os_sr_avq_durs)': '30,45,60' }
  });
  assert.equal(run.graphCalls.length, 1);
  const body = JSON.parse(run.graphCalls[0]['request/body']);
  assert.equal(body.availabilityViewInterval, 15);
  assert.equal(run.graphResponse.value[0].availabilityView.length, 32);
  assert.equal(run.writes[0]['item/SlotsJson'], '[]');
});

test('invalid or inactive TA is rejected before Graph and completes without provider data', async () => {
  const run = await execute({ readReference: async (params, name, refs) =>
    name === 'Read_ta' ? { ...refs.ta, statecode: 1 } :
      name === 'Read_query' ? query : refs.ta });
  assert.equal(run.graphCalls.length, 0);
  assert.equal(run.writes.length, 1);
  assert.equal(run.writes[0]['item/ErrorCode'], 'TA_INACTIVE');
  assert.equal(run.writes[0]['item/ProviderResponse'], null);
});

test('invalid TA mailbox control characters fail before Graph', async () => {
  const run = await execute({ readReference: async (params, name, refs) =>
    name === 'Read_ta' ? { ...refs.ta, os_sr_ta_eml: ' TA\n@example.invalid ' } :
      name === 'Read_query' ? query : refs.ta });
  assert.equal(run.graphCalls.length, 0);
  assert.equal(run.writes.length, 1);
  assert.equal(run.writes[0]['item/ProviderResponse'], null);
});

test('reference drift after Graph overrides the result with a safe failure', async () => {
  const run = await execute({ readReference: async (params, name, refs) =>
    name === 'Reread_ta' ? { ...refs.ta, os_sr_taid: ids.other } :
      name === 'Read_query' ? query : refs.ta });
  assert.equal(run.graphCalls.length, 1);
  assert.equal(run.writes.length, 1);
  assert.equal(run.writes[0]['item/TerminalStatus'], 100000003);
  assert.equal(run.writes[0]['item/ErrorCode'], 'REFERENCE_CHANGED');
  assert.equal(run.writes[0]['item/SlotsJson'], '[]');
});

test('provider failures are sanitized, are not retried, and do not send a Graph response', async () => {
  const failure = new Error('SYNTHETIC_PRIVATE_ERROR');
  failure.statusCode = 403;
  const run = await execute({ providerError: failure });
  assert.equal(run.graphCalls.length, 1);
  assert.equal(run.writes.length, 1);
  assert.equal(run.writes[0]['item/ErrorCode'], 'PROVIDER_PERMISSION');
  assert.equal(run.writes[0]['item/ProviderResponse'], null);
  assert.doesNotMatch(JSON.stringify(run.writes), /SYNTHETIC_PRIVATE_ERROR/);
});
