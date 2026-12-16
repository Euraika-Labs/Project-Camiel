'use strict';
(() => {
  const element = id => document.getElementById(id);
  const statusText = {recognized: 'Herkent zelf', supported: 'Oefent nog', explored: 'Verkend', new: 'Nog niet gezien'};
  const count = new Intl.NumberFormat('nl-BE');
  let summary = null;
  let shown = null;

  async function request(path, options) {
    const response = await fetch(path, {cache: 'no-store', ...options});
    const data = await response.json();
    if (!response.ok) throw new Error(data.error || 'De taalvoortgang kon niet worden geladen.');
    return data;
  }

  function node(tag, text, className) {
    const item = document.createElement(tag);
    if (text !== undefined) item.textContent = text;
    if (className) item.className = className;
    return item;
  }

  function render() {
    const profiles = element('language-profiles');
    profiles.replaceChildren(...['p1', 'p2', 'p3'].map((id, index) => {
      const button = node('button', `Speler ${index + 1}`);
      button.type = 'button';
      button.setAttribute('aria-pressed', String(id === shown));
      button.addEventListener('click', () => { shown = id; render(); });
      return button;
    }));
    const profile = summary.profiles[shown];
    element('language-counts').replaceChildren(...['recognized', 'supported', 'explored', 'new'].map(status => {
      const card = node('div');
      card.append(node('dt', statusText[status]), node('dd', count.format(profile.counts[status])));
      return card;
    }));
    element('language-tips').replaceChildren(...profile.tips.map(tip => node('li', `${tip.word} (${statusText[tip.status]}): ${tip.tip}`)));
    if (!profile.tips.length) element('language-tips').append(node('li', 'Alle woorden worden zelf herkend. Gebruik ze in nieuwe situaties.'));
    const activity = element('language-activity');
    activity.replaceChildren(node('strong', profile.activity.title), node('p', profile.activity.text),
      node('p', `Woorden: ${profile.activity.words.join(', ')}`, 'note'));
    const rows = Object.entries(profile.words).map(([word, stats]) => {
      const row = node('tr');
      row.append(node('td', word), node('td', statusText[stats.status], `status-${stats.status}`),
        node('td', count.format(stats.independent)), node('td', count.format(stats.assisted)),
        node('td', count.format(stats.contexts)));
      return row;
    });
    element('language-words').replaceChildren(...rows);
    element('language-empty').hidden = rows.length > 0;
    element('language-empty').textContent = 'Speler heeft nog geen woorden in de taalwereld geoefend.';
  }

  async function refresh() {
    summary = await request('/api/language');
    if (!shown) shown = summary.active;
    render();
  }

  element('language-upload').addEventListener('submit', async event => {
    event.preventDefault();
    const button = event.target.querySelector('button');
    const file = element('language-file').files[0];
    if (!file) return;
    if (file.size > 2 * 1024 * 1024) {
      element('language-status').textContent = 'Bestand is te groot (maximaal 2 MiB).';
      return;
    }
    button.disabled = true;
    element('language-status').textContent = 'Bestand controleren…';
    try {
      summary = await request('/api/language/import', {method: 'POST', body: new FormData(event.target)});
      shown = summary.active;
      render();
      element('language-status').textContent = 'Taalvoortgang geladen. Het spelbestand is niet gewijzigd.';
    } catch (error) {
      element('language-status').textContent = error.message;
    } finally {
      button.disabled = false;
    }
  });

  refresh().catch(() => { element('language-status').textContent = 'Taalvoortgang niet bereikbaar.'; });
})();
