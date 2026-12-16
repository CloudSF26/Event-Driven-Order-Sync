const { execFileSync } = require('node:child_process');
module.exports = command => JSON.parse(execFileSync('python3', [__dirname + '/store.py'], {
    input: JSON.stringify(command), encoding: 'utf8'
}));
