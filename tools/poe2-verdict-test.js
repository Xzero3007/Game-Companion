// The price check's "wear it or sell it" (qml/poe2/verdict.js) without Qt:
// node tools/poe2-verdict-test.js
const fs = require('fs')
const path = require('path')
const assert = require('assert')
const src = fs.readFileSync(path.join(__dirname, '..', 'qml', 'poe2', 'verdict.js'), 'utf8').replace(/^\.pragma library/, '')
assert.ok(!/\bfor\s*\([^)]*\bof\b/.test(src), 'verdict.js uses for…of')
const judge = new Function(src + '\nreturn judge')()
const slot = (name, dps, ehp, worn) => ({ slot: name, label: name, worn: worn || '', delta: { dps, TotalEHP: ehp } })
const word = (dps, ehp) => judge([slot('Gloves', dps, ehp)], 1000, 10000, 0, 90).word
assert.equal(word(41, 210), 'wear')
assert.equal(word(100, -400), 'wear') // +10% damage for 4% less defence
assert.equal(word(100, -900), 'mixed') // but not for 9%
assert.equal(word(-100, 300), 'mixed')
assert.equal(word(5, 50), 'even')
assert.equal(word(-5, 0), 'even')
assert.equal(word(-50, 50), 'sell')
assert.equal(word(-20, -20), 'sell')
// The better of two ring slots.
const two = judge([slot('Ring 1', -50, 0, 'Good Ring'), slot('Ring 2', 60, 0, 'Bad Ring')], 1000, 10000, 78, 65)
assert.equal(two.slot, 'Ring 2'); assert.equal(two.worn, 'Bad Ring'); assert.equal(two.tooHigh, 78)
// A build without damage (no main skill) is judged by its defence alone.
assert.equal(judge([slot('Boots', 0, 500)], 0, 10000, 0, 0).word, 'wear')
assert.equal(judge([], 1000, 1000, 0, 0), null)
console.log('verdict: ok')
