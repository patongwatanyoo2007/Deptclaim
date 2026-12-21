const assert = require('node:assert/strict');
const test = require('node:test');
const { getAvatarObjectPath } = require('../src/lib/supabase');

test('avatar cleanup only resolves public objects from the configured bucket', () => {
  const previousUrl = process.env.SUPABASE_URL;
  const previousBucket = process.env.SUPABASE_AVATAR_BUCKET;
  process.env.SUPABASE_URL = 'https://project.supabase.co';
  process.env.SUPABASE_AVATAR_BUCKET = 'profile-photos';

  try {
    assert.equal(
      getAvatarObjectPath(
        'https://project.supabase.co/storage/v1/object/public/profile-photos/7/avatar.jpg',
      ),
      '7/avatar.jpg',
    );
    assert.equal(
      getAvatarObjectPath(
        'https://another-project.supabase.co/storage/v1/object/public/profile-photos/7/avatar.jpg',
      ),
      null,
    );
    assert.equal(
      getAvatarObjectPath(
        'https://project.supabase.co/storage/v1/object/public/profile-photos/7%2F..%2Fother/avatar.jpg',
      ),
      null,
    );
    assert.equal(getAvatarObjectPath('/uploads/avatars/old-avatar.jpg'), null);
  } finally {
    if (previousUrl === undefined) delete process.env.SUPABASE_URL;
    else process.env.SUPABASE_URL = previousUrl;
    if (previousBucket === undefined) delete process.env.SUPABASE_AVATAR_BUCKET;
    else process.env.SUPABASE_AVATAR_BUCKET = previousBucket;
  }
});
