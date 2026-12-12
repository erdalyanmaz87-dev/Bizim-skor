import test from 'node:test';
import assert from 'node:assert/strict';
import createAttribution from '../google-play-attribution.js';
import account from '../account-core.js';

function capacitor(googlePlay, native = true) {
  return {
    isNativePlatform: () => native,
    getPlatform: () => 'android',
    registerPlugin: () => ({ getSource: async () => ({ googlePlay }) }),
  };
}

test('only a positive native Android installation source is counted', async () => {
  assert.equal(await createAttribution(capacitor(true)).isGooglePlay(), true);
  assert.equal(await createAttribution(capacitor(false)).isGooglePlay(), false);
  assert.equal(await createAttribution(capacitor(true, false)).isGooglePlay(), false);
});

test('login waits for a game session and retries if the server could not record it', async () => {
  let currentToken = '';
  const tokens = [];
  const refresh = createAttribution(capacitor(true)).trackLogins({
    root: new EventTarget(),
    doc: new EventTarget(),
    session: () => currentToken,
    async record(token) {
      tokens.push(token);
      return tokens.length > 1;
    },
  });
  await refresh();
  assert.deepEqual(tokens, []);
  currentToken = 'first';
  await refresh();
  await refresh();
  await refresh();
  currentToken = 'second';
  await refresh();
  assert.deepEqual(tokens, ['first', 'first', 'second']);
});

test('linking an existing player uses the normal link API, even on a Play installation', async () => {
  for (const googlePlay of [true, false]) {
    const calls = [];
    const controller = account.create({
      client: {
        async rpc(name) {
          calls.push(name);
          return { data: { player_name: 'Yeni', token: 'session' } };
        },
      },
      isGooglePlay: createAttribution(capacitor(googlePlay)).isGooglePlay,
      deviceId: () => 'device',
      storage: { getItem: () => null, setItem() {} },
    });
    await controller.createPlayer('Yeni');
    await controller.link('Mevcut', '1234');
    assert.deepEqual(calls, [
      googlePlay ? 'mobile_create_google_play_player' : 'mobile_create_player',
      'mobile_issue_player_session',
      'mobile_link_player',
      'mobile_issue_player_session',
    ]);
  }
});
