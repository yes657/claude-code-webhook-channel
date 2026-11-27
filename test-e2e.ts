// Acts as Claude Code: spawns channel.ts over stdio and exercises phase 4.
import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'
import { z } from 'zod'
import { readFileSync } from 'node:fs'

const PORT = 8797
const U = `http://127.0.0.1:${PORT}`
const auth = { authorization: `Bearer ${readFileSync('.channel-token', 'utf8').trim()}` }
let failures = 0
const check = (name: string, ok: boolean, extra = '') => {
  if (!ok) failures++
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name} ${extra}`)
}
const j = async (path: string, init: RequestInit = {}) => {
  const r = await fetch(U + path, { ...init, headers: { ...auth, ...(init.headers ?? {}) } })
  return { status: r.status, body: (await r.json()) as any }
}

const inbound: any[] = []
const verdicts: any[] = []
const client = new Client({ name: 'fake-claude-code', version: '0' }, { capabilities: {} })
client.fallbackNotificationHandler = async (n: any) => {
  if (n.method === 'notifications/claude/channel') inbound.push(n.params)
  if (n.method === 'notifications/claude/channel/permission') verdicts.push(n.params)
}
await client.connect(new StdioClientTransport({
  command: process.execPath, args: ['./channel.ts'], env: { ...process.env, CHANNEL_PORT: String(PORT) } as any,
}))
await Bun.sleep(500)

const caps = client.getServerCapabilities() as any
check('declares channel + permission + tools', !!caps.experimental?.['claude/channel'] && !!caps.experimental?.['claude/channel/permission'] && !!caps.tools)
const tools = await client.listTools()
check('lists reply tool', tools.tools.some((t) => t.name === 'reply'))

// inbound -> meta carries chat_id
const post = await j('/', { method: 'POST', body: JSON.stringify({ text: 'hi', sender: 'me', chat_id: 'chat1' }) })
await Bun.sleep(200)
check('POST / -> 202', post.status === 202 && post.body.chat_id === 'chat1')
check('notification has chat_id meta', inbound[0]?.meta?.chat_id === 'chat1' && inbound[0]?.meta?.sender === 'me')

// reply tool -> long-poll picks it up
const poll = j('/replies/chat1?wait=5')
await Bun.sleep(300)
const call = await client.callTool({ name: 'reply', arguments: { chat_id: 'chat1', text: 'hello back' } })
check('reply tool ok', (call as any).isError !== true)
const got = await poll
check('long-poll returns reply', got.status === 200 && got.body.replies?.[0]?.text === 'hello back')
check('replies drained', (await j('/replies/chat1')).body.replies.length === 0)
const bad = await client.callTool({ name: 'reply', arguments: { chat_id: '../x', text: 'y' } })
check('reply rejects bad chat_id', (bad as any).isError === true)
check('empty poll times out cleanly', (await j('/replies/none?wait=1')).body.replies.length === 0)

// permission relay
const rid = 'abcde'
await client.notification({ method: 'notifications/claude/channel/permission_request', params: { request_id: rid, tool_name: 'Bash', description: 'Run shell command', input_preview: '{"command":"ls"}' } } as any)
await Bun.sleep(200)
check('pending lists request', (await j('/permissions')).body.pending.some((p: any) => p.request_id === rid))
check('unknown id -> 404', (await j('/verdict', { method: 'POST', body: JSON.stringify({ request_id: 'zzzzz', behavior: 'allow' }) })).status === 404)
check('bad id format -> 400', (await j('/verdict', { method: 'POST', body: JSON.stringify({ request_id: 'ABCDE', behavior: 'allow' }) })).status === 400)
check('bad behavior -> 400', (await j('/verdict', { method: 'POST', body: JSON.stringify({ request_id: rid, behavior: 'maybe' }) })).status === 400)
const v = await j('/verdict', { method: 'POST', body: JSON.stringify({ request_id: rid, behavior: 'allow' }) })
await Bun.sleep(200)
check('verdict accepted', v.status === 200)
check('verdict notification reaches Claude Code', verdicts[0]?.request_id === rid && verdicts[0]?.behavior === 'allow')
check('replayed verdict -> 404', (await j('/verdict', { method: 'POST', body: JSON.stringify({ request_id: rid, behavior: 'deny' }) })).status === 404)

// auth still enforced on new routes
const noAuth = await fetch(`${U}/permissions`)
check('new routes require token', noAuth.status === 401)

await client.close()
console.log(failures === 0 ? 'ALL PASSED' : `${failures} FAILED`)
process.exit(failures === 0 ? 0 : 1)
