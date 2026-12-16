const test = require('node:test');
const assert = require('node:assert/strict');
const os = require('node:os');
const fs = require('node:fs');
const server = require('./server');
const store = require('../external-consumer/store');
test('warehouse idempotency, stock and transactional replay', async t => {
    process.env.SYNC_DB = fs.mkdtempSync(os.tmpdir()+'/wms-')+'/test.sqlite';
    server.listen(0, '127.0.0.1');
    await new Promise(resolve => server.once('listening', resolve));
    t.after(() => server.close());
    async function post(path,key,body) {
        const r = await fetch('http://127.0.0.1:'+server.address().port+'/api/v1/'+path,{
            method:'POST',headers:{'Idempotency-Key':key},body:JSON.stringify({orderId:'o',...body})
        });
        return [r.status,await r.json()];
    }
    const reserve = (key,quantity) => post('inventory/reserve',key,{items:[{sku:'A',quantity}]});
    const [code,item] = await reserve('a',2);
    assert.equal(code,201);
    assert.equal((await reserve('a',3))[0],409);
    assert.equal((await reserve('b',120))[1].available,false);
    const ship = () => post('shipments','c',{reservationId:item.reservationId});
    const result = await ship();
    assert.ok(result[1].trackingNumber);
    assert.deepEqual(result,await ship());
    store({op:'sync',key:'org:Order',replay:123,rows:[{Id:'o',Status:'Activated'}]});
    assert.equal(store({op:'read',key:'org:Order'}),123);
    assert.equal(store({op:'read',key:'org:Order:o'}).Status,'Activated');
});
