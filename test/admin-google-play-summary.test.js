const test = require('node:test');
const assert = require('node:assert/strict');
const dashboard = require('../admin-statistics-dashboard.js');

test('Google Play summary distinguishes new registrations from existing players who used the app', () => {
  const time = '2026-12-07T14:12:00Z';
  const html = dashboard.render({
    google_play_usage: {
      today_registrations: 1,
      today_players: 2,
      registrations: [{ player_name: 'Yeni_Oyuncu', registered_at: time }],
      players: [
        { player_name: 'Yeni_Oyuncu', last_seen_at: time, registered_from_play: true },
        { player_name: '<Eski_Oyuncu>', last_seen_at: time, registered_from_play: false },
      ],
    },
  });
  const [registrations, signIns] = html.split('Google Play Uygulamasından Giriş Yapanlar');
  assert.ok(registrations.includes('Bugün yeni kayıt: <b>1</b> · Bugün giriş yapan oyuncu: <b>2</b>'));
  assert.match(registrations, /Yeni_Oyuncu.*Kayıt:.*17:12/);
  assert.doesNotMatch(registrations, /Eski_Oyuncu/);
  assert.match(signIns, /&lt;Eski_Oyuncu&gt;.*Son giriş:/);
  assert.doesNotMatch(signIns, /<Eski_Oyuncu>/);
  assert.match(dashboard.render({}), /Google Play kayıtları şu anda alınamıyor/);
});
