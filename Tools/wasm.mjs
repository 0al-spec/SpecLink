import { WASI } from 'node:wasi'
import { readFile } from 'node:fs/promises'

const wasi = new WASI({version: 'preview1', args: ['route-demo'], env: {}, preopens: {}})
const module = await WebAssembly.compile(await readFile(process.argv[2]))
const instance = await WebAssembly.instantiate(module, wasi.getImportObject())
process.exitCode = wasi.start(instance)
