(function () {
  'use strict';

  const invitePattern = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
  const invite = new URL(location.href).searchParams.get('meydan');
  const token = () => localStorage.getItem('bizimSkorFriendToken');
  const make = (tag, text) => Object.assign(document.createElement(tag), {textContent: text});
  const card = document.createElement('dialog');
  card.className = 'bs-match-challenge';
  card.setAttribute('aria-label', 'Arkadaşına Meydan Oku');
  const heading = make('h2', 'Arkadaşına Meydan Oku');
  const close = make('button', 'Kapat');
  close.type = 'button';
  close.onclick = () => card.close();
  const content = document.createElement('div');
  content.setAttribute('aria-live', 'polite');
  card.append(heading, close, content);
  document.body.append(card);
  let revision = 0;
  card.addEventListener('close', () => { revision++; });

  function action(label, callback) {
    const button = make('button', label);
    button.type = 'button';
    button.onclick = callback;
    return button;
  }

  function share(row, match) {
    const url = new URL('https://bizimskor.com/');
    url.searchParams.set('meydan', row.id);
    const message = match + ' maçında skor tahminime meydan oku! ' + url;
    const link = make('a', 'WhatsApp ile davet et');
    link.href = 'https://wa.me/?text=' + encodeURIComponent(message);
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
    return link;
  }

  function playerResult(name, home, away, points) {
    const section = make('div', '');
    section.append(make('strong', name), make('span', points == null ?
      'Tahmin kaydı yok' : home + '–' + away + ' · ' + points + ' puan'));
    return section;
  }

  function draw(data, fromInvite) {
    content.replaceChildren(make('h3', data.match));
    if (data.open && !fromInvite && !data.challenges.some(row => row.mine)) {
      content.append(action('WhatsApp daveti oluştur', () => open('create', data.fixture_id)));
    }
    if (!data.challenges.length && !data.open) content.append(make('p', 'Bu maç için meydan okuman yok.'));
    for (const row of data.challenges) {
      const section = make('section', '');
      section.append(make('h4', row.opponent ? row.creator + ' ve ' + row.opponent : row.creator));
      if (row.final) {
        section.append(make('p', 'Maç sonucu: ' + row.home + '–' + row.away));
        const columns = make('div', '');
        columns.className = 'bs-challenge-results';
        columns.append(playerResult(row.creator, row.a_home, row.a_away, row.a_points),
          playerResult(row.opponent, row.b_home, row.b_away, row.b_points));
        section.append(columns);
        let outcome = 'Karşılaştırma için iki oyuncunun da tahmini gerekli.';
        if (row.a_points != null && row.b_points != null) {
          outcome = row.a_points === row.b_points ? 'Berabere' :
            (row.a_points > row.b_points ? row.creator : row.opponent) + ' kazandı!';
        }
        section.append(make('p', outcome));
      } else if (row.can_join) {
        section.append(action('Meydan okumayı kabul et', () => open('join', null, row.id)));
      } else if (row.mine && !row.opponent && data.open) {
        section.append(share(row, data.match));
      } else {
        section.append(make('p', row.opponent ? 'Maç bitince tahminler burada görünecek.' :
          data.open ? 'Arkadaşının katılması bekleniyor.' : 'Davet süresi sona erdi.'));
      }
      if (data.open && row.opponent && fromInvite) {
        section.append(action('Maç tahminine git', async () => {
          card.close();
          document.querySelector('[data-simple-nav="pred"]')?.click();
          await window.loadPredictionWeeks?.(data.week);
          const match = document.querySelector('[data-friend-challenge-fixture="' + Number(data.fixture_id) + '"]');
          match?.scrollIntoView({block: 'center'});
          match?.querySelector('input:not(:disabled)')?.focus({preventScroll: true});
        }));
      }
      content.append(section);
    }
  }

  function drawHistory(pairs) {
    heading.textContent = 'Meydan Okumalarım';
    content.replaceChildren();
    if (!pairs.length) content.append(make('p', 'Henüz kabul edilmiş bir meydan okuman yok.'));
    for (const pair of pairs) {
      const row = make('section', '');
      row.append(action(pair.rival + ' · ' + pair.my_wins + '–' + pair.rival_wins, () => drawPair(pair, pairs)));
      content.append(row);
    }
  }

  function drawPair(pair, pairs) {
    heading.textContent = pair.rival;
    content.replaceChildren(action('Rakiplere Dön', () => drawHistory(pairs)));
    const total = make('section', '');
    const score = make('div', '');
    score.className = 'bs-challenge-results';
    const myName = localStorage.getItem('bizimSkorName') || 'Sen';
    for (const [name, wins] of [[myName, pair.my_wins], [pair.rival, pair.rival_wins]]) {
      const side = make('div', '');
      side.append(make('strong', name), make('span', wins + ' galibiyet'));
      score.append(side);
    }
    total.append(score, make('p', 'Son 10 meydan okuma'));
    content.append(total);
    const date = new Intl.DateTimeFormat('tr-TR', { dateStyle: 'medium', timeZone: 'Europe/Istanbul' });
    for (const match of pair.matches) {
      const row = make('section', '');
      row.append(make('h4', match.match));
      if (match.kickoff) row.append(make('small', date.format(new Date(match.kickoff))));
      if (match.home_score == null) {
        row.append(make('p', 'Maç sonucu bekleniyor.'));
      } else {
        row.append(make('p', 'Maç sonucu ' + match.home_score + '–' + match.away_score));
        const points = make('div', '');
        points.className = 'bs-challenge-results';
        for (const [name, value] of [[myName, match.my_points], [pair.rival, match.rival_points]]) {
          const side = make('div', '');
          side.append(make('strong', name), make('span', value == null ? 'Tahmin kaydı yok' : value + ' puan'));
          points.append(side);
        }
        const { my_points: a, rival_points: b } = match;
        const outcome = a == null || b == null ? 'Galibiyet yazılmadı' :
          a === b ? 'Berabere · Galibiyet yazılmadı' : (a > b ? myName : pair.rival) + ' kazandı';
        row.append(points, make('p', outcome));
      }
      content.append(row);
    }
  }

  async function openHistory() {
    const current = ++revision;
    const session = token();
    heading.textContent = 'Meydan Okumalarım';
    if (!card.open) card.showModal();
    content.replaceChildren(make('p', session ? 'Yükleniyor…' : 'Devam etmek için BizimSkor hesabına giriş yap.'));
    if (!session) return;
    try {
      const { data, error } = await window.sb.rpc('get_my_friend_match_challenges', { p_token: session });
      if (current !== revision || token() !== session) return;
      if (error) throw error;
      drawHistory(data || []);
    } catch {
      if (current !== revision || token() !== session) return;
      content.replaceChildren(make('p', 'Meydan okumalar yüklenemedi.'), action('Tekrar Dene', openHistory));
    }
  }

  window.BizimSkorFriendChallenges = { openHistory };

  async function open(operation, fixture, id) {
    const current = ++revision;
    const session = token();
    heading.textContent = 'Arkadaşına Meydan Oku';
    if (!card.open) card.showModal();
    content.replaceChildren(make('p', session ? 'Yükleniyor…' : 'Devam etmek için BizimSkor hesabına giriş yap.'));
    if (!session) return;
    try {
      const {data, error} = await window.sb.rpc('friend_match_challenge', {
        p_token: session, p_action: operation, p_fixture_id: fixture || null, p_id: id || null
      });
      if (current !== revision || token() !== session) return;
      if (error) throw error;
      draw(data, Boolean(id));
    } catch (error) {
      if (current === revision) content.replaceChildren(make('p', error.message || 'Meydan okuma yüklenemedi.'));
    }
  }

  function mount() {
    for (const row of document.querySelectorAll('[data-friend-challenge-fixture]')) {
      if (row.nextElementSibling?.classList.contains('bs-challenge-trigger')) continue;
      const button = action('Arkadaşına meydan oku', () =>
        open('list', Number(row.dataset.friendChallengeFixture)));
      button.className = 'bs-challenge-trigger';
      row.after(button);
    }
  }

  for (const id of ['fx', 'predictionState']) {
    const host = document.getElementById(id);
    if (host) new MutationObserver(mount).observe(host, {childList: true, subtree: true});
  }
  mount();
  if (invitePattern.test(invite || '')) {
    const showInvite = () => open('view', null, invite);
    window.addEventListener('bizimskor:session-ready', showInvite);
    if (document.readyState === 'complete') showInvite();
    else window.addEventListener('load', showInvite, {once: true});
  }
  window.addEventListener('bizimskor:logged-out', () => { if (card.open) card.close(); });
  window.addEventListener('storage', event => {
    if (event.key === 'bizimSkorFriendToken' && card.open) card.close();
  });
})();
