-- Hardening: make the "blobs" storage bucket private (signed-in users only).
-- RUN THIS ONLY AFTER the new code (supashim.js fetch handler) is deployed on Vercel,
-- otherwise the studio cannot read stored files.

update storage.buckets set public = false where id = 'blobs';

drop policy if exists "blobs bucket is publicly readable" on storage.objects;
drop policy if exists "blobs bucket readable by signed-in users" on storage.objects;
create policy "blobs bucket readable by signed-in users"
  on storage.objects for select
  to authenticated
  using (bucket_id = 'blobs');

-- Also in the Supabase dashboard: Authentication -> Sign In / Providers ->
-- turn OFF "Allow new users to sign up" so only users you add can enter.
