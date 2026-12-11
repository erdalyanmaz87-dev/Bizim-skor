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

  let recipientNames = {};

  async function loadRecipientNames(session) {
    const { data, error } = await window.sb.rpc('friend_challenge_recipient_names', { p_token: session });
    return error ? {} : data || {};
  }

  function recipientEditor(row) {
    const form = document.createElement('form');
    const label = make('label', 'Davet edilen oyuncu ');
    const input = document.createElement('input');
    input.type = 'text';
    input.maxLength = 60;
    input.value = recipientNames[row.id] || '';
    label.append(input);
    const save = make('button', 'Adı Kaydet');
    save.type = 'submit';
    const status = make('p', '');
    status.setAttribute('role', 'status');
    form.append(label, save, status);
    form.onsubmit = async event => {
      event.preventDefault();
      save.disabled = true;
      const session = token();
      try {
        const { data, error } = await window.sb.rpc('friend_challenge_recipient_names', {
          p_token: session, p_id: row.id, p_name: input.value.trim()
        });
        if (error) throw error;
        if (token() !== session || !form.isConnected) return;
        recipientNames = data || {};
        status.textContent = recipientNames[row.id] ? 'Bekleyen davet · ' + recipientNames[row.id] : 'Oyuncu adı kaldırıldı.';
      } catch {
        status.textContent = 'Oyuncu adı kaydedilemedi.';
      } finally {
        save.disabled = false;
      }
    };
    return form;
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
    if (!fromInvite) {
      const invitation = data.challenges.find(row => row.mine && !row.opponent);
      if (data.open && invitation) {
        content.append(recipientEditor(invitation), share(invitation, data.match));
      } else {
        content.append(make('p', 'Bu maçın davet süresi sona erdi.'));
      }
      return;
    }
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
      if (data.open && row.opponent) {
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

  function historySummary(pairs) {
    const stats = { wins: 0, draws: 0, losses: 0, waiting: 0, unscored: 0, pending: 0, expired: 0 };
    for (const pair of pairs) {
      stats.wins += pair.my_wins;
      stats.losses += pair.rival_wins;
      for (const match of pair.matches) {
        if (pair.rival == null) {
          if (match.open) stats.pending++;
          else stats.expired++;
        } else if (match.home_score == null) {
          stats.waiting++;
        } else if (match.my_points == null || match.rival_points == null) {
          stats.unscored++;
        } else if (match.my_points === match.rival_points) {
          stats.draws++;
        }
      }
    }

    const summary = make('section', '');
    const total = Object.values(stats).reduce((sum, value) => sum + value, 0);
    summary.append(
      make('h4', total + ' meydan okuma'),
      make('p', stats.wins + ' galibiyet · ' + stats.draws + ' beraberlik · ' + stats.losses + ' mağlubiyet')
    );
    for (const [count, label] of [
      [stats.waiting, 'maç sonucu bekleniyor'],
      [stats.unscored, 'eksik tahminli maç'],
      [stats.pending, 'açık davet'],
      [stats.expired, 'süresi dolan davet']
    ]) {
      if (count) summary.append(make('p', count + ' ' + label));
    }
    return summary;
  }

  function drawHistory(pairs) {
    heading.textContent = 'Meydan Okumalarım';
    content.replaceChildren();
    if (pairs.length) content.append(historySummary(pairs));
    else content.append(make('p', 'Henüz bir meydan okuman yok.'));
    for (const pair of pairs) {
      const row = make('section', '');
      const label = pair.rival == null ? 'Kabul edilmemiş davetler · ' + pair.matches.length :
        pair.rival + ' · ' + pair.my_wins + '–' + pair.rival_wins;
      row.append(action(label, () => drawPair(pair, pairs)));
      content.append(row);
    }
  }

  function drawPair(pair, pairs) {
    heading.textContent = pair.rival ?? 'Kabul edilmemiş davetler';
    content.replaceChildren(action('Rakiplere Dön', () => drawHistory(pairs)));
    const myName = localStorage.getItem('bizimSkorName') || 'Sen';
    if (pair.rival != null) content.append(historySummary([pair]));
    const date = new Intl.DateTimeFormat('tr-TR', { dateStyle: 'medium', timeZone: 'Europe/Istanbul' });
    for (const match of pair.matches) {
      const row = make('section', '');
      row.append(make('h4', match.match));
      if (match.kickoff) row.append(make('small', date.format(new Date(match.kickoff))));
      if (pair.rival == null) {
        row.append(make('p', match.open ? 'Arkadaşının katılması bekleniyor.' : 'Davet süresi sona erdi.'));
        row.append(recipientEditor(match));
        if (match.open) row.append(share(match, match.match));
      } else if (match.home_score == null) {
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
      const [{ data, error }, names] = await Promise.all([
        window.sb.rpc('get_my_friend_match_challenges', { p_token: session }),
        loadRecipientNames(session).catch(() => ({}))
      ]);
      if (current !== revision || token() !== session) return;
      if (error) throw error;
      recipientNames = names;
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
      const [{data, error}, names] = await Promise.all([
        window.sb.rpc('friend_match_challenge', {
          p_token: session, p_action: operation, p_fixture_id: fixture || null, p_id: id || null
        }),
        operation === 'create' ? loadRecipientNames(session).catch(() => ({})) : Promise.resolve({})
      ]);
      if (current !== revision || token() !== session) return;
      if (error) throw error;
      recipientNames = names;
      draw(data, Boolean(id));
    } catch (error) {
      if (current === revision) content.replaceChildren(make('p', error.message || 'Meydan okuma yüklenemedi.'));
    }
  }

  function mount() {
    for (const row of document.querySelectorAll('[data-friend-challenge-fixture]')) {
      if (row.nextElementSibling?.classList.contains('bs-challenge-trigger')) continue;
      const button = action('Arkadaşına meydan oku', () =>
        open('create', Number(row.dataset.friendChallengeFixture)));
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
