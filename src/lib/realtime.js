const { getSupabaseClient } = require('./supabase');

let refreshChannel;

async function publishRefresh() {
  try {
    const supabase = getSupabaseClient();
    if (!supabase) return;

    if (!refreshChannel) {
      refreshChannel = supabase.channel('deptclaim:refresh');
    }

    const status = await refreshChannel.send({
      type: 'broadcast',
      event: 'refresh',
      payload: {},
    });
    if (status !== 'ok') {
      throw new Error(`Supabase Realtime broadcast returned "${status}"`);
    }
  } catch (error) {
    console.error('Could not publish Supabase Realtime refresh:', error);
  }
}

module.exports = { publishRefresh };
