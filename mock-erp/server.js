const http = require('node:http');
const store = require('../external-consumer/store');
const server = http.createServer(async (req, res) => {
    function send(code, body) {
        res.writeHead(code, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify(body));
    }
    const key = req.headers['idempotency-key'];
    if (req.method !== 'POST' || !/^\/api\/v1\/(inventory\/reserve|shipments)$/.test(req.url))
        return send(404, {});
    if (!key) return send(400, { error: 'Missing idempotency key' });
    if (process.env.MOCK_FAILURE) return send(Number(process.env.MOCK_FAILURE), {});
    try {
        let data = '';
        for await (const chunk of req) {
            data += chunk;
            if (data.length > 500000) return send(413, {});
        }
        const body = JSON.parse(data);
        if (!body.orderId) return send(400, {});
        send(...store({ op: 'wms', key, path: req.url.slice(8), body }));
    } catch (e) { send(e instanceof SyntaxError ? 400 : 500, {}); }
});
if (require.main === module) server.listen(Number(process.env.PORT || 3000), '127.0.0.1');
module.exports = server;
