import { withSupabase } from '@supabase/server'

const BUCKET = 'user-media'
const FOLDERS = ['covers', 'avatars', 'receipts']

const fail = (step: string, status = 500) => Response.json({ error: step }, { status })

export default {
  fetch: withSupabase({ auth: 'user' }, async (req, ctx) => {
    if (req.method !== 'POST') return fail('method_not_allowed', 405)

    const userId = ctx.userClaims?.id
    if (!userId) return fail('no_user', 401)

    const files = ctx.supabaseAdmin.storage.from(BUCKET)
    for (const folder of FOLDERS) {
      while (true) {
        const { data: page, error: listError } = await files.list(`${userId}/${folder}`, { limit: 100 })
        if (listError) return fail('list_files')
        if (page.length === 0) break

        const paths = page.map((file) => `${userId}/${folder}/${file.name}`)
        const { data: removed, error: removeError } = await files.remove(paths)
        if (removeError || removed.length === 0) return fail('remove_files')
      }
    }

    const { error } = await ctx.supabaseAdmin.auth.admin.deleteUser(userId)
    if (error && error.status !== 404) return fail('delete_user')

    return new Response(null, { status: 204 })
  }),
}
