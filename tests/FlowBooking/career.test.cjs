'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const ui=require('../../solutions/CandidateConsole/WebResources/os_/bso/manual-career.js');
const forms=require('../../automation/Round1Booking/career-forms.json');
const row={statecode:0,os_sr_lgcar_ttl:"Tester's role",os_sr_lgcar_extid:'000001',
    os_sr_lgcar_url:'https://www.lego.com/en-us/careers/job/synthetic-test',os_sr_lgcar_ctry:'VN',os_sr_lgcarid:'synthetic'};
const api=(entities,nextLink)=>({retrieveMultipleRecords:async (table,q)=>{
    assert.equal(table,'os_sr_lgcar');
    assert.match(decodeURIComponent(q),/top=2.*statecode eq 0.*'VN'.*'Tester''s role'/);
    return {entities,nextLink};
}});
test('one exact title and complete unambiguous result only',async()=>{
    const find=(...a)=>ui.find(row.os_sr_lgcar_ttl,api(...a));
    assert.equal(await find([row]),row);
    for(const rows of [[],[row,row],[{...row,os_sr_lgcar_ttl:"TESTER'S ROLE"}],[{...row,statecode:1}]])
        assert.equal(await find(rows),null);
    assert.equal(await find([row],'more'),null);
});
test('preserve text ID, country and official job detail URL',()=>{
    assert(ui.valid(row));
    for(const change of [{os_sr_lgcar_extid:1},{os_sr_lgcar_ctry:'US'},{os_sr_lgcar_ttl:' '},
        {os_sr_lgcar_url:'https://www.lego.com.fake/en-us/careers/job/fake'},
        {os_sr_lgcar_url:'https://www.lego.com/en-us/careers/'}]) assert(!ui.valid({...row,...change}));
    let blocked=false;
    ui.adminSave({getFormContext:()=>({ui:{getFormType:()=>2,clearFormNotification(){},setFormNotification(){}},
        getAttribute:k=>({getValue:()=>row[k],getIsDirty:()=>true})}),getEventArgs:()=>({preventDefault(){blocked=true;}})});
    assert(blocked);
});
test('editors get suggestions without autosave, disabled and concurrent manual selections are preserved',async()=>{
    let value,disabled=false;
    const form={ui:{clearFormNotification(){},setFormNotification(){}},getControl:()=>({getDisabled:()=>disabled}),
        getAttribute:k=>k==='os_sr_cand_pos'?{getValue:()=>[{name:row.os_sr_lgcar_ttl}]}:
            {getValue:()=>value,setValue:v=>value=v,fireOnChange(){}}};
    await ui.suggest(form,api([row]));
    assert.equal(value[0].id,row.os_sr_lgcarid);
    value=null;disabled=true;
    await ui.suggest(form,api([row]));
    assert.equal(value,null);
    disabled=false;
    const request=ui.suggest(form,api([row]));
    value=[{id:'manual'}];
    await request;
    assert.equal(value[0].id,'manual');
});
test('native lookup command never writes and all configured handlers exist',async()=>{
    for(const name of [forms.admin.onLoad,forms.admin.onSave,forms.candidate.onLoad,forms.candidate.readOnlySelectionCommand])
        assert.equal(typeof ui[name.split('.')[1]],'function');
    let message;
    global.Xrm={Utility:{lookupObjects:async opts=>{
        assert(opts.disableMru);
        assert.match(opts.filters[0].filterXml,/statecode.*VN/);
        return [{id:'synthetic'}];
    }},WebApi:{retrieveRecord:async()=>row}};
    try{
        await ui.selectPosting({ui:{setFormNotification:text=>message=text}});
        assert.match(message,/000001.*not been saved/);
    }finally{delete global.Xrm;}
});
