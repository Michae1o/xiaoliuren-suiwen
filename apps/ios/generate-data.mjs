// 生成 iOS 原生版数据和提示词。--check 只比较，不写文件。
import fs from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as P from '../shared-judgment/src/prompt.js'
import * as FU from '../shared-judgment/src/followup.js'

// JudgeData.kt is the portable table for the public mobile reader. Read its
// literal declarations without a Kotlin toolchain or a Kotlin runtime in iOS.
const fields = {
  Gong: 'jx wx fw sz gan gan2 gx gxNote act ben san ying ji lei xing ganWhy',
  Cat: 'name kw luo tips',
  LunarYear: 'ny leap days'
}
const dataFile = new URL('../android/kuikly/shared/src/commonMain/kotlin/com/xlr/k/judge/JudgeData.kt', import.meta.url)
const declarations = fs.readFileSync(dataFile, 'utf8').split(/^internal val /m).slice(1)
const J = Object.fromEntries(declarations.map(declaration => {
  const entry = declaration.match(/^(\w+):[^=]+=\s*([\s\S]+)$/)
  if (!entry) throw new Error('Unrecognized judgment declaration')
  const [, name, expression] = entry
  return [name, literal(name, expression)]
}))

function literal(name, text) {
  const tokens = /\s*(?:"(?:[^"\\]|\\.)*"|-?\d+|\w+|[(),=])/gy
  let token
  function read() {
    const offset = tokens.lastIndex
    const match = tokens.exec(text)
    if (!match) {
      if (text.slice(offset).trim()) throw new Error(`${name}: invalid literal at byte ${offset}`)
      token = undefined
      return
    }
    token = match[0].trim()
  }
  function take(expected) {
    if (token !== expected) throw new Error(`${name}: expected ${expected}, got ${token}`)
    read()
  }
  function value() {
    const word = token
    if (!word) throw new Error(`${name}: unexpected end of literal`)
    read()
    if (word.startsWith('"')) return JSON.parse(word.replace(/\\\$/g, '$'))
    if (/^-?\d+$/.test(word)) return Number(word)
    if (word === 'null') return null
    if (word !== 'listOf' && word !== 'mapOf' && !Object.hasOwn(fields, word)) {
      throw new Error(`${name}: unsupported literal ${word}`)
    }
    take('(')
    const values = []
    const keys = fields[word]?.split(' ')
    while (token !== ')') {
      if (keys && token === keys[values.length]) {
        read()
        take('=')
      }
      const first = value()
      if (word === 'mapOf') {
        take('to')
        values.push([first, value()])
      } else values.push(first)
      if (token === ')') break
      take(',')
    }
    take(')')
    if (word === 'listOf') return values
    if (word === 'mapOf') return Object.fromEntries(values)
    if (keys.length !== values.length) throw new Error(`${name}: wrong number of ${word} fields`)
    return Object.fromEntries(keys.map((key, i) => [key, values[i]]))
  }
  read()
  const result = value()
  if (token !== undefined) throw new Error(`${name}: unexpected token ${token}`)
  return result
}

function output(file, lines) {
  const target = fileURLToPath(new URL('./iosApp/Judge/' + file, import.meta.url))
  const data = lines.join('\n')
  if (process.argv.includes('--check')) {
    if (fs.readFileSync(target, 'utf8') !== data) {
      throw new Error(file + ' 与共享源不一致，请核对后运行 node apps/ios/generate-data.mjs')
    }
    console.log(file, '与共享源一致')
  } else {
    fs.writeFileSync(target, data)
  }
}

function qs(s) {
  let out = ''
  for (const ch of String(s ?? '')) {
    if (ch === '\\') out += '\\\\'
    else if (ch === '"') out += '\\"'
    else if (ch === '\n') out += '\\n'
    else if (ch === '\r') out += '\\r'
    else if (ch === '\t') out += '\\t'
    else out += ch
  }
  return '"' + out + '"'
}

function arrStr(arr) {
  if (!arr || !arr.length) return '[]'
  return '[' + arr.map(qs).join(', ') + ']'
}

function mapStr(obj) {
  if (!obj) return 'nil'
  const entries = Object.entries(obj)
  if (!entries.length) return '[:]'
  return '[\n' + entries.map(([k, v]) => `        ${qs(k)}: ${qs(v)}`).join(',\n') + '\n    ]'
}

const o = []
o.push('import Foundation')
o.push('')
o.push('// 由 apps/ios/generate-data.mjs 从开源手机版 JudgeData.kt 生成。')
o.push('')
o.push('struct JudgeGong {')
o.push('    let jx: String, wx: String, fw: String, sz: String')
o.push('    let gan: String, gan2: String, gx: String, gxNote: String, act: String')
o.push('    let ben: String, san: String, ying: String, ji: String')
o.push('    let lei: String, xing: String, ganWhy: String')
o.push('}')
o.push('')
o.push('struct JudgeCat {')
o.push('    let name: String, kw: [String], luo: [String: String]?, tips: [String]')
o.push('}')
o.push('')
o.push('struct JudgeLunarYear {')
o.push('    let ny: String, leap: Int, days: [Int]')
o.push('}')
o.push('')
o.push('enum JudgeData {')
o.push('    static let gong: [String] = ' + arrStr(J.GONG))
o.push('    static let zhi: [String] = ' + arrStr(J.ZHI))
o.push('    static let zwx: [String] = ' + arrStr(J.ZWX))
o.push('    static let zyy: [String] = ' + arrStr(J.ZYY))
o.push('    static let ganYinyang: [String] = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]')
o.push('')

// G
for (const name of J.GONG) {
  const g = J.G[name]
  const id = 'g_' + J.GONG.indexOf(name)
  o.push(`    private static let ${id} = JudgeGong(`)
  o.push(`        jx: ${qs(g.jx)}, wx: ${qs(g.wx)}, fw: ${qs(g.fw)}, sz: ${qs(g.sz)},`)
  o.push(`        gan: ${qs(g.gan)}, gan2: ${qs(g.gan2)}, gx: ${qs(g.gx)}, gxNote: ${qs(g.gxNote ?? '')}, act: ${qs(g.act)},`)
  o.push(`        ben: ${qs(g.ben)}, san: ${qs(g.san)}, ying: ${qs(g.ying)}, ji: ${qs(g.ji)},`)
  o.push(`        lei: ${qs(g.lei ?? '')}, xing: ${qs(g.xing)}, ganWhy: ${qs(g.ganWhy)}`)
  o.push('    )')
}
o.push('    static let G: [String: JudgeGong] = [')
J.GONG.forEach((name, i) => {
  o.push(`        ${qs(name)}: g_${i}${i === J.GONG.length - 1 ? '' : ','}`)
})
o.push('    ]')
o.push('')

o.push('    static let GYY: [String: String] = ' + mapStr(J.GYY))
o.push('    static let YAO: [String: String] = ' + mapStr(J.YAO))
o.push('    static let GUA_XIANG: [String: String] = ' + mapStr(J.GUA_XIANG))
o.push('    static let SHENG: [String: String] = ' + mapStr(J.SHENG))
o.push('    static let KE: [String: String] = ' + mapStr(J.KE))
o.push('    static let GLOSS: [String: String] = ' + mapStr(J.GLOSS))
o.push('    static let COMMON: [String: String] = ' + mapStr(
  Object.fromEntries(Object.entries(J.COMMON).filter(([, v]) => typeof v === 'string'))
))
o.push('    static let COMMON_XINFA: [String] = ' + arrStr(J.COMMON_XINFA))
o.push('    static let YQ: [String: String] = ' + mapStr(J.YQ))
o.push('')

// CATS (split per category to keep Swift type-checking instant)
const catKeys = Object.keys(J.CATS)
o.push('    static let catOrder: [String] = ' + arrStr(catKeys))
for (const k of catKeys) {
  const c = J.CATS[k]
  o.push(`    private static let cat_${k} = JudgeCat(`)
  o.push(`        name: ${qs(c.name)},`)
  o.push(`        kw: ${arrStr(c.kw)},`)
  o.push(`        luo: ${mapStr(c.luo)},`)
  o.push(`        tips: ${arrStr(c.tips)}`)
  o.push('    )')
}
o.push('    static let CATS: [String: JudgeCat] = [')
catKeys.forEach((k, i) => {
  o.push(`        ${qs(k)}: cat_${k}${i === catKeys.length - 1 ? '' : ','}`)
})
o.push('    ]')
o.push('')

// LUNAR
const lunarEntries = Object.entries(J.LUNAR)
o.push('    static let LUNAR: [Int: JudgeLunarYear] = [')
lunarEntries.forEach(([y, v], i) => {
  const ny = Array.isArray(v) ? v[0] : v.ny
  const leap = Array.isArray(v) ? v[1] : v.leap
  const days = Array.isArray(v) ? v[2] : v.days
  o.push(`        ${y}: JudgeLunarYear(ny: ${qs(ny)}, leap: ${leap}, days: [${days.join(', ')}])${i === lunarEntries.length - 1 ? '' : ','}`)
})
o.push('    ]')
o.push('}')
o.push('')

output('JudgeData.swift', o)

const sw = []
sw.push('import Foundation')
sw.push('')
sw.push('/* ⚠ 由 apps/ios/generate-data.mjs 从 apps/shared-judgment 的 SYS 导出，勿手改。 */')
sw.push('')
sw.push('enum PromptData {')
sw.push('    static let sys: String = ' + qs(P.SYS))
sw.push('')
sw.push('')
sw.push('    static let followHead: String = ' + qs(FU.FOLLOW_HEAD))
sw.push('    static let followLJudge: String = ' + qs(FU.FOLLOW_LABEL.judge))
sw.push('    static let followLDuanci: String = ' + qs(FU.FOLLOW_LABEL.duanci))
sw.push('    static let followLAsked: String = ' + qs(FU.FOLLOW_LABEL.asked))
sw.push('    static let followLFirst: String = ' + qs(FU.FOLLOW_LABEL.first))
sw.push('    static let followLAsk: String = ' + qs(FU.FOLLOW_LABEL.ask))
sw.push('    static let followLRules: String = ' + qs(FU.FOLLOW_LABEL.rules))
sw.push('    static let followQPre: String = ' + qs(FU.FOLLOW_LABEL.qPre))
sw.push('    static let followAPre: String = ' + qs(FU.FOLLOW_LABEL.aPre))
sw.push('    static let followColon: String = ' + qs(FU.FOLLOW_LABEL.colon))
sw.push('')
sw.push('    static let followRules: [String] = [')
FU.FOLLOW_RULES.forEach((r, i) => {
  sw.push('        ' + qs(r) + (i === FU.FOLLOW_RULES.length - 1 ? '' : ','))
})
sw.push('    ]')
sw.push('}')
sw.push('')
output('PromptData.swift', sw)
