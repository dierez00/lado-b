import { createIgnitor, fail } from './ignitor.js'

createIgnitor().httpServer().start().catch(fail)
