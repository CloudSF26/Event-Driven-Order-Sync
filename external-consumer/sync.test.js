const test = require('node:test');
const assert = require('node:assert/strict');
const sync = require('./index');
const store = require('./store');
const fs = require('node:fs');
const os = require('node:os');
test('commits ERP rows and offsets together, stops on gaps', async () => {
    process.env.SYNC_DB = fs.mkdtempSync(os.tmpdir()+'/cdc-')+'/test.sqlite';
    const Id = '801000000000001AAA';
    const header = {recordIds:[Id],changeType:'UPDATE',changedFields:['Status']};
    const data = {payload:{ChangeEventHeader:header},event:{replayId:17}};
    const conn = {query:async () => ({records:[{Id,Status:'Activated'}]})};
    await sync(conn,'sf','Order',data);
    assert.equal(store({op:'read',key:'sf:'+Id}).Status,'Activated');
    header.changeType='GAP_UPDATE';
    data.event.replayId=21;
    await assert.rejects(sync(conn,'sf','Order',data));
    assert.equal(store({op:'read',key:'sf'}),17);
});
