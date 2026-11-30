import { createIgnitor, fail } from './ignitor.js'

createIgnitor().ace().handle(process.argv.slice(2)).catch(fail)
