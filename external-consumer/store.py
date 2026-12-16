"""Local SQLite transactions shared by the mock warehouse and the CDC listener."""
import json, os, sqlite3, sys, uuid

def apply(db, cmd):
    db.execute("CREATE TABLE IF NOT EXISTS entries (id TEXT PRIMARY KEY, body TEXT)")
    db.execute("BEGIN IMMEDIATE")
    def read(key):
        row = db.execute("SELECT body FROM entries WHERE id=?", (key,)).fetchone()
        return json.loads(row[0]) if row else None
    def write(key, value):
        db.execute("INSERT OR REPLACE INTO entries VALUES (?,?)", (key,json.dumps(value)))
    if cmd['op']=='read':
        return read(cmd['key'])
    if cmd['op']=='sync':
        prefix = cmd['key']+':'
        for record in cmd['rows']:
            write(prefix+record['Id'],record)
        write(cmd['key'],cmd['replay'])
        return len(cmd['rows'])
    key = 'wms:'+cmd['key']
    body = cmd['body']
    prior = read(key)
    if prior:
        if prior['request'] != body or prior['path'] != cmd['path']:
            return [409, {'error':'Key reused with different request'}]
        return prior['response']
    if cmd['path']=='inventory/reserve':
        items=body.get('items')
        if not items or any(not i.get('sku') or i.get('quantity',0)<=0 for i in items):
            return [400, {'error':'Missing SKU or quantity'}]
        ok=all(i['quantity']<=100 for i in items)
        result={'available':ok}
        if ok:
            rid='RES-'+uuid.uuid4().hex
            write(rid,body['orderId'])
            result['reservationId']=rid
    else:
        rid=body.get('reservationId','')
        if not rid.startswith('RES-') or read(rid)!=body['orderId']:
            return [400,{'error':'Invalid reservation'}]
        result={'carrier':'Mock','trackingNumber':'TRK-'+uuid.uuid4().hex}
    response=[201,result]
    write(key,dict(request=body,path=cmd['path'],response=response))
    return response

if __name__=='__main__':
    with sqlite3.connect(os.environ.get('SYNC_DB','order-sync.sqlite')) as db:
        result=apply(db,json.load(sys.stdin))
    print(json.dumps(result))
