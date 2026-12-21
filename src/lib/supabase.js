const { createClient } = require('@supabase/supabase-js');
const fs = require('fs/promises');
const path = require('path');

let client;

function getSupabaseClient() {
  const url = process.env.SUPABASE_URL;
  const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !serviceRoleKey) return null;

  if (!client) {
    client = createClient(url, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
  }
  return client;
}

function getAvatarBucket() {
  return process.env.SUPABASE_AVATAR_BUCKET || 'profile-photos';
}

function getAvatarObjectPath(avatarUrl) {
  if (typeof avatarUrl !== 'string' || !process.env.SUPABASE_URL) return null;

  try {
    const url = new URL(avatarUrl);
    const supabaseOrigin = new URL(process.env.SUPABASE_URL).origin;
    const prefix = `/storage/v1/object/public/${getAvatarBucket()}/`;
    if (url.origin !== supabaseOrigin || !url.pathname.startsWith(prefix)) return null;
    const objectPath = decodeURIComponent(url.pathname.slice(prefix.length));
    if (objectPath.split('/').some((part) => !part || part === '.' || part === '..')) {
      return null;
    }
    return objectPath;
  } catch {
    return null;
  }
}

async function removeAvatar(avatarUrl) {
  const legacyPrefix = '/uploads/avatars/';
  if (typeof avatarUrl === 'string' && avatarUrl.startsWith(legacyPrefix)) {
    const filename = path.basename(avatarUrl);
    if (filename === avatarUrl.slice(legacyPrefix.length)) {
      await fs.rm(path.join(__dirname, '../../uploads/avatars', filename), { force: true });
    }
    return;
  }

  const objectPath = getAvatarObjectPath(avatarUrl);
  if (!objectPath) return;
  const supabase = getSupabaseClient();
  if (!supabase) return;

  const { error } = await supabase.storage.from(getAvatarBucket()).remove([objectPath]);
  if (error) throw error;
}

module.exports = {
  getAvatarBucket,
  getAvatarObjectPath,
  getSupabaseClient,
  removeAvatar,
};
