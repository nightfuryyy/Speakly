// CI runs without network, owner credentials or the site checkout. The
// optional extra check reads tracked bytes from the approved Site commit.
import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import { readFileSync } from "node:fs"
const fixture = JSON.parse(readFileSync(new URL("../Fixtures/config-contract.json", import.meta.url)))
const swift = path => readFileSync(new URL("../Packages/SpeaklyKit/Sources/" + path + ".swift", import.meta.url), "utf8")
const policy = swift("SpeaklyCore/AIClient")
const recovery = swift("SpeaklyCore/AIRecovery")
const wire = swift("SpeaklyServices/AIHTTP")
const config = swift("SpeaklyFeatures/AISettingsScreen")
assert.equal(fixture.siteReference, "afe790a66aa61b02d1a8b12a451ece6d38711f66")
assert.deepEqual(fixture.providers, ["gemini", "groq", "router", "compatible"])
assert.deepEqual(fixture.recording.turns, ["gemini", "groq", "groq", "gemini"])
assert.equal(fixture.gemini.length, 5)
assert.equal(Object.keys(fixture.presets).length, 5)
assert.equal(fixture.recording.connected, false)
for (const item of [...fixture.gemini, fixture.groq, fixture.router, ...Object.values(fixture.presets)]) {
  assert.ok(policy.includes('"' + item + '"'))
}
for (const [name, url] of Object.entries(fixture.presets)) {
  assert.equal(new URL(url).protocol, 'https:')
  assert.match(new URL(url).hostname,/^(openrouter\.ai|api\.(groq\.com|deepseek\.com|mistral\.ai|together\.xyz))$/)
  assert.ok(policy.includes('("' + name + '", "' + url + '")'))
}
assert.ok(recovery.includes("[.gemini, .groq, .groq, .gemini]"))
assert.ok(recovery.includes("number == 2 ? 5 : 0") && recovery.includes("left <= 120"))
assert.ok(wire.includes("completionHandler(nil)") && wire.includes("URLSessionConfiguration.ephemeral"))
assert.ok(!/UserDefaults|@AppStorage|OSLog|print\(|__speakly/.test([wire,policy,config].join("\n")))
assert.ok(!wire.includes("inlineData") && !wire.includes("audio/wav"))
const checkout = process.argv[2]
if (checkout) {
  const file = name => execFileSync("git",["-C",checkout,"show",fixture.siteReference+":src/"+name],{encoding:"utf8"})
  const source = file("gemini.js")
  const compatible = file("compatible.js")
  const retries = file("recordingRetry.js")
  const coach = file("coach.js")
  const errors = file("errorCodes.js")
  const allow = source.match(/export const models = \[([^\]]+)\]/)[1]
  const hydrogen = source.match(/export const hydrogen = '([^']+)'/)[1]
  const models = allow.replace("hydrogen","'" + hydrogen + "'").match(/'[^']+'/g).map(x=>x.slice(1,-1))
  assert.deepEqual(models, fixture.gemini)
  assert.ok(source.includes("groqCoachModel = '" + fixture.groq + "'"))
  assert.ok(coach.includes("model: '" + fixture.router + "'"))
  for (const [name, url] of Object.entries(fixture.presets)) {
    assert.ok(compatible.includes(name) && compatible.includes("'" + url + "'"))
  }
  assert.ok(retries.includes("['Gemini', 'Groq', 'Groq', 'Gemini']"))
  assert.ok(retries.includes("120_000") && retries.includes("5000"))
  for (const model of fixture.unconnectedModels) assert.ok(errors.includes("'" + model + "'"))
  for (const op of fixture.operationCodes) assert.ok(errors.includes("['" + op + "'"))
}
console.log("AI config contract: 4 provider options; 5 Gemini models; 5 approved HTTPS presets; no audio route")
