(function(root){
  'use strict';
  const categories = {
    10: 'Tam Skor',
    6: 'Doğru Sonuç ve Gol Farkı',
    4: 'Doğru Sonuç ve Toplam Gol',
    2: 'Sadece Doğru Sonuç',
    0: 'Yanlış Sonuç'
  };
  const categoryOrder = [10, 6, 4, 2, 0];
  const sortLabels = [
    ['accuracy', 'Maç Sonucunu Bilme Oranı'],
    ...categoryOrder.slice(0, -1).map(key => [String(key), categories[key]]),
    ['points', 'Toplam Puan']
  ];

  function summarize(matches){
    const counts = {0: 0, 2: 0, 4: 0, 6: 0, 10: 0};
    let points = 0;
    for(const match of matches){
      counts[match.category]++;
      points += Number(match.points);
    }
    const correct = matches.length - counts[0];
    return {matches, counts, correct, points, accuracy: matches.length ? correct / matches.length : 0};
  }

  const teamAliases = new Map([
    ['erzurumspor', 'Erzurumspor FK'],
    ['erzurumspor fk', 'Erzurumspor FK'],
    ['amedspor', 'Amed SK'],
    ['amed sk', 'Amed SK'],
    ['amed sfk', 'Amed SK'],
    ['c rizespor', 'Çaykur Rizespor'],
    ['caykur rizespor', 'Çaykur Rizespor'],
    ['rizespor', 'Çaykur Rizespor']
  ]);

  function teamName(name){
    const key = name.toLocaleLowerCase('tr-TR').normalize('NFD')
      .replace(/\p{M}/gu,'').replace(/ı/g,'i').replace(/[.\s]+/g,' ').trim();
    return teamAliases.get(key) ?? name;
  }

  function groupTeams(matches){
    const groups = new Map();
    for(const match of matches){
      for(const team of new Set([teamName(match.home_team), teamName(match.away_team)])){
        if(!groups.has(team)) groups.set(team, []);
        groups.get(team).push(match);
      }
    }
    return [...groups].map(([name, rows]) => ({name, ...summarize(rows)}));
  }

  function rankTeams(teams, sort){
    const metric = team => team.counts[sort] ?? team[sort];
    return [...teams].sort((a,b) => metric(b) - metric(a)
      || b.matches.length - a.matches.length || a.name.localeCompare(b.name,'tr'));
  }

  function mount({client, panel, storage, escape}){
    const leagues = panel.querySelectorAll('[data-stat-league]');
    const output = panel.querySelector('[data-stat-output]');
    let competition = leagues[0].dataset.statLeague;
    let sort = 'accuracy';
    let matches = [];
    let requestId = 0;
    const percent = stats => '%' + Math.round(stats.accuracy * 100);
    const message = text => { output.innerHTML = '<p role="status">' + escape(text) + '</p>'; };

    function renderTeam(team, returnIndex){
      output.innerHTML = `
        <button type="button" data-team-back>Takım sıralamasına dön</button>
        <h3 tabindex="-1">${escape(team.name)}</h3>
        <p><strong>${percent(team)}</strong> maç sonucu isabeti · ${team.matches.length} maçın ${team.correct}’sinde sonucu doğru bildin.</p>
        <table aria-label="Takım tahmin kategorileri"><tbody>${categoryOrder.map(key =>
          `<tr><th scope="row">${categories[key]}</th><td>${team.counts[key]}</td></tr>`
        ).join('')}<tr><th scope="row">Toplam Puan</th><td>${team.points}</td></tr></tbody></table>
        <h4>Maç Geçmişi</h4>
        ${team.matches.map(row => `<div class="history-match">
          <div class="history-real">${escape(teamName(row.home_team))} <b>${row.real_home}–${row.real_away}</b> ${escape(teamName(row.away_team))}</div>
          <div class="history-pred">${row.week}. hafta · Tahminin <b>${row.predicted_home}–${row.predicted_away}</b></div>
          <div class="history-pred">${categories[row.category]} · ${row.points} puan</div>
        </div>`).join('')}`;
      output.querySelector('h3').focus();
      output.querySelector('[data-team-back]').onclick = () => {
        renderRanking();
        output.querySelectorAll('[data-team-index]')[returnIndex]?.focus();
      };
    }

    function renderRanking(focusSort = false){
      if(!matches.length){
        message('Bu ligde tahmin girdiğin ve sonuçlanmış maç bulunmuyor.');
        return;
      }
      const summary = summarize(matches);
      const teams = rankTeams(groupTeams(matches),sort);
      const value = team => sort === 'accuracy' ? percent(team)
        : sort === 'points' ? team.points + ' puan' : team.counts[sort] + ' maç';
      output.innerHTML = `
        <p>${matches.length} tahmin · ${summary.correct} doğru sonuç · <b>${percent(summary)} isabet</b> · ${summary.counts[10]} tam skor</p>
        <span id="prediction-stat-sort-label">Takımları sırala</span>
        <details class="bs-prediction-stat-sort">
          <summary aria-labelledby="prediction-stat-sort-label prediction-stat-sort-value">
            <span id="prediction-stat-sort-value">${sortLabels.find(([key]) => key === sort)[1]}</span>
          </summary>
          <div role="group" aria-labelledby="prediction-stat-sort-label">${sortLabels.map(([key,label]) =>
            `<button type="button" data-stat-sort="${key}" aria-pressed="${key === sort}">${label}</button>`
          ).join('')}</div>
        </details>
        <div class="bs-prediction-stat-teams">${teams.map((team,index) => `
          <button type="button" data-team-index="${index}">
            <span>${index + 1}. ${escape(team.name)}<small>${team.correct} / ${team.matches.length} doğru sonuç</small></span>
            <strong>${value(team)}</strong>
          </button>`).join('')}</div>`;
      const picker = output.querySelector('details');
      const trigger = picker.querySelector('summary');
      picker.querySelectorAll('[data-stat-sort]').forEach(button => {
        button.onclick = () => {
          sort = button.dataset.statSort;
          picker.open = false;
          renderRanking(true);
        };
      });
      picker.onkeydown = event => {
        if(event.key === 'Escape' && picker.open){
          picker.open = false;
          trigger.focus();
          event.stopPropagation();
        }
      };
      if(focusSort) trigger.focus();
      output.querySelectorAll('[data-team-index]').forEach((button,index) => {
        button.onclick = () => renderTeam(teams[index],index);
      });
    }

    async function load(){
      const id = ++requestId;
      const token = storage.getItem('bizimSkorFriendToken');
      leagues.forEach(button => button.setAttribute('aria-pressed', String(button.dataset.statLeague === competition)));
      if(!token){
        message('Tahmin istatistiklerini görmek için hesabına giriş yap.');
        return;
      }
      message('Tahmin istatistikleri yükleniyor…');
      try{
        const result = await client.rpc('get_my_prediction_statistics',{
          p_token: token, p_competition: competition, p_season: '2026/27'
        });
        if(id !== requestId || storage.getItem('bizimSkorFriendToken') !== token) return;
        if(result.error) throw result.error;
        matches = result.data || [];
        renderRanking();
      }catch(error){
        if(id !== requestId) return;
        message(/oturum/i.test(error.message)
          ? 'Oturumun sona erdi. İstatistiklerini görmek için yeniden giriş yap.'
          : 'İstatistikler yüklenemedi. Tekrar denemek için lig sekmesine dokun.');
      }
    }

    leagues.forEach(button => {
      button.onclick = () => { competition = button.dataset.statLeague; load(); };
    });
    root.addEventListener?.('bizimskor:logged-out', () => { matches = []; load(); });
    return {load};
  }

  const api = {mount, summarize, groupTeams, rankTeams};
  if(typeof module === 'object' && module.exports) module.exports = api;
  else root.BizimSkorPredictionStatistics = api;
})(globalThis);
