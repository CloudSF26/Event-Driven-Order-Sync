const { Connection } = require('@jsforce/jsforce-node');
const { StreamingExtension } = require('@jsforce/jsforce-node/lib/api/streaming');
const store = require('./store');
const fields = {
    Account: 'Id,Name,Customer_Tier__c,BillingStreet,BillingCity,BillingState,BillingCountry,BillingPostalCode',
    Order: 'Id,AccountId,Status,EffectiveDate,ShippingStreet,ShippingCity,ShippingState,ShippingPostalCode,ShippingCountry',
    OrderItem: 'Id,OrderId,Product2Id,Quantity,UnitPrice'
};
async function sync(conn, key, entity, data) {
    const header = data.payload.ChangeEventHeader;
    const replay = data.event.replayId;
    if (!Number.isSafeInteger(replay) || header.changeType.includes('GAP') ||
        !header.recordIds?.length) throw Error('Reconciliation required');
    const ids = header.recordIds;
    if (ids.some(id => !/^[a-zA-Z0-9]{15}([a-zA-Z0-9]{3})?$/.test(id))) throw Error('Invalid ID');
    const rows = [];
    // Read current projections so an old replay never overwrites newer field values.
    const relevant = header.changeType !== 'UPDATE' || header.changedFields.some(field =>
        fields[entity].split(',').includes(field) || /^(Shipping|Billing)Address$/.test(field));
    if (relevant) {
        for (let i=0; i<ids.length; i+=100) {
            const group = ids.slice(i,i+100);
            const result = await conn.query('SELECT '+fields[entity]+' FROM '+entity+
                " WHERE Id IN ('"+group.join("','")+"')");
            const current = new Map(result.records.map(({attributes, ...row}) => [row.Id,row]));
            for (const Id of group) {
                if (!current.has(Id) && header.changeType !== 'DELETE')
                    throw Error('Missing record. Check access and reconcile.');
                rows.push(current.get(Id) || {Id,deleted:true});
            }
        }
    }
    store({op:'sync',key,rows,replay});
    console.log(entity, header.changeType, rows.length, 'rows, replay', replay);
}
async function main() {
    const conn = new Connection({instanceUrl:process.env.SF_INSTANCE_URL,
        accessToken:process.env.SF_ACCESS_TOKEN,version:'68.0'});
    const identity = await conn.identity();
    for (const entity of Object.keys(fields)) {
        const channel = '/data/'+entity+'ChangeEvent';
        const key = identity.organization_id+':'+channel;
        const replay = store({op:'read',key}) ?? -1;
        const client = conn.streaming.createClient([
            new StreamingExtension.AuthFailure(stop),
            new StreamingExtension.Replay(channel,replay)
        ]);
        let queue = Promise.resolve();
        await client.subscribe(channel, data => {
            queue = queue.then(() => sync(conn,key,entity,data)).catch(stop);
        });
        console.log('Listening',channel);
    }
}
function stop() {
    console.error('Consumer stopped. Check authentication, access and replay retention before restarting.');
    process.exit(1);
}
if (require.main === module) main().catch(stop);
module.exports = sync;
