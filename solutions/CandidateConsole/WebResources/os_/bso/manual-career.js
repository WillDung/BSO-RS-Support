// Model-driven form library. Native security controls persistence. No automatic import or save.
var BsoCareer = (() => {
    'use strict';
    const table = 'os_sr_lgcar', link = 'os_sr_cand_lgcar';
    const fields = ['os_sr_lgcarid','os_sr_lgcar_ttl','os_sr_lgcar_extid','os_sr_lgcar_url','os_sr_lgcar_ctry','statecode'];
    const active = "<filter><condition attribute='statecode' operator='eq' value='0'/>" +
        "<condition attribute='os_sr_lgcar_ctry' operator='eq' value='VN'/></filter>";
    const pending = new WeakMap();
    function valid(row) {
        if (row.statecode !== 0 || row.os_sr_lgcar_ctry !== 'VN' || !row.os_sr_lgcar_ttl?.trim() ||
            typeof row.os_sr_lgcar_extid !== 'string' || !/^[0-9]{1,100}$/.test(row.os_sr_lgcar_extid)) return false;
        try {
            const url = new URL(row.os_sr_lgcar_url);
            return url.origin === 'https://www.lego.com' && !url.username && !url.password &&
                /^\/[a-z]{2}-[a-z]{2}\/careers\/job\/[a-z0-9-]+\/?$/i.test(url.pathname);
        } catch { return false; }
    }
    function adminLoad(context) {
        const form = context.getFormContext();
        if (form.ui.getFormType() === 1) form.getAttribute('os_sr_lgcar_ctry').setValue('VN');
        else form.getControl('os_sr_lgcar_extid').setDisabled(true);
    }
    function adminSave(context) {
        const form = context.getFormContext();
        form.ui.clearFormNotification('career-source');
        const row = Object.fromEntries(fields.slice(1,-1).map(k=>[k,form.getAttribute(k)?.getValue()]));
        if (!valid({...row,statecode:0}) || (form.ui.getFormType() !== 1 &&
                form.getAttribute('os_sr_lgcar_extid').getIsDirty())) {
            context.getEventArgs().preventDefault();
            form.ui.setFormNotification('Check the original Job ID, title, VN country and official LEGO Careers job URL.','ERROR','career-source');
        }
    }
    function choice(row) {
        return {id:row.os_sr_lgcarid,entityType:table,name:row.os_sr_lgcar_ttl};
    }
    async function find(title, api) {
        if (!title?.trim()) return null;
        const filter = "statecode eq 0 and os_sr_lgcar_ctry eq 'VN' and os_sr_lgcar_ttl eq '" +
            title.replaceAll("'","''") + "'";
        const page = await api.retrieveMultipleRecords(table,'?$select='+fields.join(',')+
            '&$top=2&$filter='+encodeURIComponent(filter));
        const row = page.entities[0];
        return !page.nextLink && page.entities.length===1 && valid(row) &&
            row.os_sr_lgcar_ttl === title ? row : null;
    }
    function title(form) { return form.getAttribute('os_sr_cand_pos')?.getValue()?.[0]?.name; }
    async function suggest(form, api) {
        const field = form.getAttribute(link);
        const stamp = {};
        pending.set(form, stamp);
        form.ui.clearFormNotification('career-match');
        const name = title(form);
        if (field.getValue()?.length) return;
        try {
            const row = await find(name,api);
            if (pending.get(form)!==stamp || field.getValue()?.length || title(form)!==name) return;
            if (row && !form.getControl(link).getDisabled()) {
                field.setValue([choice(row)]);
                field.fireOnChange();
                return;
            }
            form.ui.setFormNotification(row ? 'Suggested Job ID '+row.os_sr_lgcar_extid+'. Ask an authorized editor to link it.' :
                'Choose an active Vietnam posting by Job ID. No unique exact title match.', 'INFO','career-match');
        } catch {
            if (pending.get(form)===stamp) form.ui.setFormNotification('Could not verify the Career list. Leave the link unchanged.','WARNING','career-match');
        }
    }
    function candidateLoad(context) {
        const form = context.getFormContext();
        const control = form.getControl(link);
        control.addPreSearch(()=>control.addCustomFilter(active,table));
        form.getAttribute(link).addOnChange(()=>{
            pending.delete(form);
            form.ui.clearFormNotification('career-match');
        });
        form.getAttribute('os_sr_cand_pos').addOnChange(()=>suggest(form,Xrm.WebApi));
        return suggest(form,Xrm.WebApi);
    }
    // Read-only command for BSOs. Never enable a disabled lookup or patch the Candidate.
    async function selectPosting(primaryControl) {
        const result = await Xrm.Utility.lookupObjects({entityTypes:[table],allowMultiSelect:false,
            disableMru:true,filters:[{entityLogicalName:table,filterXml:active}]});
        if (!result?.length) return;
        const row = await Xrm.WebApi.retrieveRecord(table,result[0].id.replace(/[{}]/g,''),'?$select='+fields.join(','));
        if (!valid(row)) throw Error('Select an active verified Vietnam posting.');
        primaryControl.ui.setFormNotification('Selected Job ID '+row.os_sr_lgcar_extid+
            '. Give this ID to the authorized Candidate editor. This selection has not been saved.','INFO','career-match');
    }
    return {valid,find,adminLoad,adminSave,candidateLoad,selectPosting,suggest};
})();
if (typeof module !== 'undefined') module.exports = BsoCareer;
