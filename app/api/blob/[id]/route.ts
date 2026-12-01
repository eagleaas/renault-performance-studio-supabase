import { NextResponse } from 'next/server';

// Stored files now live in a PRIVATE Supabase Storage bucket. The studio reads them in the
// browser (src/lib/supashim.js) with the signed-in user's session, so this old public
// redirect route is intentionally disabled.
export async function GET() {
  return NextResponse.json({ error: 'Not found' }, { status: 404 });
}
