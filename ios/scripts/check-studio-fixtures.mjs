import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const root = resolve(process.env.SPEAKLY_WEB_SOURCE_ROOT || resolve(import.meta.dirname, '../..'))
const load = relative => import(pathToFileURL(resolve(root, relative)))
const { catalog, studioLesson } = await load('src/studio.js')
const { audioKinds, validateAudio } = await load('src/studioAudio.js')
const fixtures = JSON.parse(await readFile(new URL('../Fixtures/studio-v60-wire.json', import.meta.url), 'utf8'))
const modes = [...Object.keys(catalog), ...audioKinds]
assert.deepEqual(fixtures.map(exercise => exercise.kind), modes)
const plugins = Object.fromEntries(audioKinds.map(kind => [kind, { validate: data => validateAudio(kind, data) }]))
for (const example of fixtures) assert.deepEqual(studioLesson(example, plugins), example)
console.log('All 10 synthetic Studio fixtures match web v60’s normalized stored exercise fields.')
