/*
 * Xtream Player - versão LG webOS (web app).
 * Compatível com webOS 5 (Chromium 68): sem "?.", sem "??".
 */
(function () {
  'use strict';

  var KEY = {
    LEFT: 37, UP: 38, RIGHT: 39, DOWN: 40, OK: 13,
    BACK: 461, ESC: 27, CH_UP: 33, CH_DOWN: 34, INFO: 457
  };
  var STORAGE_KEY = 'xtream_account';
  var VISIBLE_ROWS = 9;

  var S = {
    screen: 'login',
    account: null,       // {server, username, password}
    userInfo: {},
    format: 'm3u8',
    categories: [],      // [{id, name}]
    catIndex: 0,
    selectedCat: -1,
    channels: [],        // [{id, num, name, icon}]
    chIndex: 0,
    column: 0,           // 0 = categorias, 1 = canais
    cache: {},
    loginFocus: 0,
    playIndex: 0,
    overlayTimer: null,
    epgToken: 0,
    keyboardOpen: false
  };

  function $(id) { return document.getElementById(id); }

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }

  function show(screen) {
    ['login', 'home', 'player'].forEach(function (id) {
      $(id).classList.toggle('hidden', id !== screen);
    });
    S.screen = screen;
  }

  function setLoading(on) { $('loading').classList.toggle('hidden', !on); }

  function exitApp() {
    if (window.webOS && window.webOS.platformBack) window.webOS.platformBack();
    else if (window.PalmSystem && window.PalmSystem.platformBack) window.PalmSystem.platformBack();
    else window.close();
  }

  // ---------------------------------------------------------------- API ---

  function normalizeServer(s) {
    s = String(s || '').trim();
    if (!/^https?:\/\//i.test(s)) s = 'http://' + s;
    return s.replace(/\/+$/, '');
  }

  function apiUrl(params) {
    var a = S.account;
    var q = 'username=' + encodeURIComponent(a.username) +
            '&password=' + encodeURIComponent(a.password);
    Object.keys(params || {}).forEach(function (k) {
      q += '&' + k + '=' + encodeURIComponent(params[k]);
    });
    return a.server + '/player_api.php?' + q;
  }

  function getJSON(params) {
    return fetch(apiUrl(params)).then(function (r) {
      if (!r.ok) throw new Error('O servidor respondeu com erro ' + r.status + '.');
      return r.json().catch(function () { throw new Error('Resposta inválida do servidor.'); });
    }, function () {
      throw new Error('Não foi possível conectar ao servidor.');
    });
  }

  function doLoginRequest() {
    return getJSON({}).then(function (data) {
      if (!data || typeof data.user_info !== 'object') {
        throw new Error('Este endereço não parece ser um servidor Xtream Codes.');
      }
      var ui = data.user_info;
      if (String(ui.auth) !== '1') throw new Error('Usuário ou senha inválidos.');
      var status = String(ui.status || '');
      if (status && status.toLowerCase() !== 'active') throw new Error('Conta com status: ' + status + '.');
      S.userInfo = ui;
      var f = Array.isArray(ui.allowed_output_formats) ? ui.allowed_output_formats.map(String) : [];
      // A TV da LG toca HLS (.m3u8) nativamente.
      S.format = (f.length === 0 || f.indexOf('m3u8') >= 0) ? 'm3u8' : 'ts';
    });
  }

  function liveUrl(ch) {
    var a = S.account;
    return a.server + '/live/' + encodeURIComponent(a.username) + '/' +
           encodeURIComponent(a.password) + '/' + ch.id + '.' + S.format;
  }

  function b64(s) {
    if (!s) return '';
    try { return decodeURIComponent(escape(atob(s))); } catch (e) { return String(s); }
  }

  function getEpg(streamId, limit) {
    return getJSON({ action: 'get_short_epg', stream_id: streamId, limit: limit })
      .then(function (d) {
        var now = Date.now();
        return ((d && d.epg_listings) || []).map(function (e) {
          var st = parseInt(e.start_timestamp, 10) * 1000;
          var en = parseInt(e.stop_timestamp, 10) * 1000;
          return { title: b64(e.title), start: st, end: en };
        }).filter(function (e) { return e.end > now && !isNaN(e.start); })
          .sort(function (a, b) { return a.start - b.start; });
      });
  }

  function hhmm(ms) {
    var d = new Date(ms);
    return ('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2);
  }

  // -------------------------------------------------------------- LOGIN ---

  var loginEls = ['in-server', 'in-user', 'in-pass', 'btn-login'];

  function focusLogin(i) {
    S.loginFocus = Math.max(0, Math.min(loginEls.length - 1, i));
    loginEls.forEach(function (id, k) { $(id).classList.toggle('focused', k === S.loginFocus); });
    $(loginEls[S.loginFocus]).focus();
  }

  function submitLogin() {
    var acc = {
      server: normalizeServer($('in-server').value),
      username: $('in-user').value.trim(),
      password: $('in-pass').value
    };
    if (!$('in-server').value.trim() || !acc.username || !acc.password) {
      $('login-error').textContent = 'Preencha servidor, usuário e senha.';
      return;
    }
    $('login-error').textContent = '';
    S.account = acc;
    setLoading(true);
    doLoginRequest().then(function () {
      try { localStorage.setItem(STORAGE_KEY, JSON.stringify(acc)); } catch (e) { /* ignora */ }
      setLoading(false);
      openHome();
    }).catch(function (err) {
      setLoading(false);
      $('login-error').textContent = err.message;
    });
  }

  function loginKey(k) {
    if (k === KEY.DOWN) focusLogin(S.loginFocus + 1);
    else if (k === KEY.UP) focusLogin(S.loginFocus - 1);
    else if (k === KEY.OK) {
      if (S.loginFocus === loginEls.length - 1) submitLogin();
      else $(loginEls[S.loginFocus]).focus(); // abre o teclado da TV
    } else if (k === KEY.BACK) exitApp();
    else return false;
    return true;
  }

  // --------------------------------------------------------------- HOME ---

  function openHome() {
    show('home');
    var exp = parseInt(S.userInfo.exp_date, 10);
    $('account-info').textContent = S.account.username +
      (exp ? '  ·  vence em ' + new Date(exp * 1000).toLocaleDateString('pt-BR') : '');
    if (S.categories.length) { renderHome(); return; }
    setLoading(true);
    getJSON({ action: 'get_live_categories' }).then(function (cats) {
      S.categories = [{ id: '', name: 'Todos os canais' }].concat(
        (Array.isArray(cats) ? cats : []).map(function (c) {
          return { id: String(c.category_id), name: String(c.category_name || 'Sem nome') };
        }));
      S.categories.push({ id: '__logout', name: 'Sair da conta' });
      setLoading(false);
      S.catIndex = 0;
      S.column = 0;
      renderHome();
      selectCategory(0);
    }).catch(function (err) {
      setLoading(false);
      S.categories = [{ id: '__retry', name: 'Tentar de novo' }, { id: '__logout', name: 'Sair da conta' }];
      $('ch-status').textContent = err.message;
      renderHome();
    });
  }

  function selectCategory(i, focusChannels) {
    var cat = S.categories[i];
    if (!cat) return;
    if (cat.id === '__logout') { logout(); return; }
    if (cat.id === '__retry') { S.categories = []; openHome(); return; }
    S.selectedCat = i;
    S.channels = [];
    S.chIndex = 0;
    var cached = S.cache[cat.id];
    if (cached) {
      S.channels = cached;
      if (focusChannels && cached.length) S.column = 1;
      renderHome();
      return;
    }
    $('ch-status').textContent = 'Carregando canais...';
    renderHome();
    var params = { action: 'get_live_streams' };
    if (cat.id) params.category_id = cat.id;
    getJSON(params).then(function (list) {
      var chs = (Array.isArray(list) ? list : []).map(function (c) {
        return {
          id: parseInt(c.stream_id, 10),
          num: c.num,
          name: String(c.name || '').trim(),
          icon: String(c.stream_icon || '').trim()
        };
      }).filter(function (c) { return !isNaN(c.id); });
      S.cache[cat.id] = chs;
      if (S.selectedCat === i) {
        S.channels = chs;
        if (focusChannels && chs.length && S.screen === 'home') S.column = 1;
        renderHome();
      }
    }).catch(function (err) {
      if (S.selectedCat === i) { $('ch-status').textContent = err.message; }
    });
  }

  // Desenha só as linhas visíveis (listas de IPTV podem ter milhares de canais).
  function windowStart(index, total) {
    var start = index - Math.floor(VISIBLE_ROWS / 2);
    return Math.max(0, Math.min(start, total - VISIBLE_ROWS));
  }

  function renderHome() {
    var cats = S.categories;
    var cs = windowStart(S.catIndex, cats.length);
    var html = '';
    for (var i = cs; i < Math.min(cats.length, cs + VISIBLE_ROWS); i++) {
      var cls = (i === S.catIndex ? 'cursor ' : '') + (i === S.selectedCat ? 'selected' : '');
      html += '<li class="' + cls + '">' + esc(cats[i].name) + '</li>';
    }
    $('cat-list').innerHTML = html;
    $('cat-list').classList.toggle('inactive', S.column !== 0);

    var chs = S.channels;
    if (S.selectedCat >= 0 && chs.length) {
      $('ch-status').textContent = S.categories[S.selectedCat].name + ' (' + chs.length + ' canais)';
    } else if (S.selectedCat >= 0 && S.cache[S.categories[S.selectedCat].id]) {
      $('ch-status').textContent = 'Nenhum canal nesta categoria.';
    }
    var hs = windowStart(S.chIndex, chs.length);
    html = '';
    for (var j = hs; j < Math.min(chs.length, hs + VISIBLE_ROWS); j++) {
      var c = chs[j];
      var logo = c.icon
        ? '<img src="' + esc(c.icon) + '" onerror="this.style.visibility=\'hidden\'">'
        : '<span class="noimg"></span>';
      html += '<li class="' + (j === S.chIndex ? 'cursor' : '') + '">' + logo +
        (c.num ? '<span class="num">' + esc(c.num) + '</span>' : '') + esc(c.name) + '</li>';
    }
    $('ch-list').innerHTML = html;
    $('ch-list').classList.toggle('inactive', S.column !== 1);
  }

  function homeKey(k) {
    if (S.column === 0) {
      if (k === KEY.DOWN) S.catIndex = Math.min(S.categories.length - 1, S.catIndex + 1);
      else if (k === KEY.UP) S.catIndex = Math.max(0, S.catIndex - 1);
      else if (k === KEY.OK) selectCategory(S.catIndex, true);
      else if (k === KEY.RIGHT) { if (S.channels.length) S.column = 1; }
      else if (k === KEY.BACK) { exitApp(); return true; }
      else return false;
    } else {
      if (k === KEY.DOWN) S.chIndex = Math.min(S.channels.length - 1, S.chIndex + 1);
      else if (k === KEY.UP) S.chIndex = Math.max(0, S.chIndex - 1);
      else if (k === KEY.CH_DOWN) S.chIndex = Math.min(S.channels.length - 1, S.chIndex + VISIBLE_ROWS);
      else if (k === KEY.CH_UP) S.chIndex = Math.max(0, S.chIndex - VISIBLE_ROWS);
      else if (k === KEY.LEFT || k === KEY.BACK) S.column = 0;
      else if (k === KEY.OK) { play(S.chIndex); return true; }
      else return false;
    }
    renderHome();
    return true;
  }

  function logout() {
    try { localStorage.removeItem(STORAGE_KEY); } catch (e) { /* ignora */ }
    S.account = null; S.categories = []; S.channels = []; S.cache = {};
    S.selectedCat = -1; S.catIndex = 0; S.chIndex = 0;
    $('ch-status').textContent = '';
    show('login');
    focusLogin(0);
  }

  // ------------------------------------------------------------- PLAYER ---

  var video = $('video');

  function play(index) {
    var n = S.channels.length;
    if (!n) return;
    S.playIndex = ((index % n) + n) % n;
    var ch = S.channels[S.playIndex];
    show('player');
    $('play-error').classList.add('hidden');
    $('spinner').classList.remove('hidden');
    video.src = liveUrl(ch);
    var p = video.play();
    if (p && p.catch) p.catch(function () { /* o evento "error" cuida disso */ });

    $('ov-name').textContent = (ch.num ? ch.num + '  ' : '') + ch.name;
    $('ov-logo').style.visibility = ch.icon ? 'visible' : 'hidden';
    if (ch.icon) $('ov-logo').src = ch.icon;
    $('ov-now').textContent = '';
    $('ov-next').textContent = '';
    $('ov-progress').style.width = '0';
    showOverlay();

    var token = ++S.epgToken;
    getEpg(ch.id, 4).then(function (list) {
      if (token !== S.epgToken) return;
      var now = Date.now(), cur = null, next = null;
      list.forEach(function (e) {
        if (!cur && e.start <= now && now < e.end) cur = e;
        else if (e.start > now && !next) next = e;
      });
      if (cur) {
        $('ov-now').textContent = hhmm(cur.start) + ' – ' + hhmm(cur.end) + '   ' + cur.title;
        var pct = Math.round(100 * (now - cur.start) / (cur.end - cur.start));
        $('ov-progress').style.width = Math.max(0, Math.min(100, pct)) * 6 + 'px';
      } else {
        $('ov-now').textContent = 'Sem informação de programação';
      }
      if (next) $('ov-next').textContent = 'A seguir: ' + hhmm(next.start) + '  ' + next.title;
    }).catch(function () { /* sem EPG */ });
  }

  function stopVideo() {
    video.pause();
    video.removeAttribute('src');
    video.load();
  }

  function showOverlay() {
    clearTimeout(S.overlayTimer);
    $('overlay').classList.remove('off');
    S.overlayTimer = setTimeout(function () { $('overlay').classList.add('off'); }, 5000);
  }

  function toggleOverlay() {
    if ($('overlay').classList.contains('off')) showOverlay();
    else { clearTimeout(S.overlayTimer); $('overlay').classList.add('off'); }
  }

  video.addEventListener('playing', function () {
    $('spinner').classList.add('hidden');
    $('play-error').classList.add('hidden');
  });
  video.addEventListener('waiting', function () { $('spinner').classList.remove('hidden'); });
  video.addEventListener('error', function () {
    if (S.screen !== 'player' || !video.getAttribute('src')) return;
    $('spinner').classList.add('hidden');
    $('play-error').textContent = 'Não foi possível reproduzir este canal.';
    $('play-error').classList.remove('hidden');
  });

  function playerKey(k) {
    if (k === KEY.UP || k === KEY.CH_UP) play(S.playIndex - 1);
    else if (k === KEY.DOWN || k === KEY.CH_DOWN) play(S.playIndex + 1);
    else if (k === KEY.OK || k === KEY.INFO) toggleOverlay();
    else if (k === KEY.LEFT || k === KEY.RIGHT) showOverlay();
    else if (k === KEY.BACK || k === KEY.ESC) {
      stopVideo();
      S.chIndex = S.playIndex;
      S.column = 1;
      show('home');
      renderHome();
    } else return false;
    return true;
  }

  // ------------------------------------------------------------ TECLADO ---

  document.addEventListener('keydown', function (ev) {
    var k = ev.keyCode;
    var handled = false;
    if (S.screen === 'login') handled = loginKey(k);
    else if (S.screen === 'home') handled = homeKey(k);
    else if (S.screen === 'player') handled = playerKey(k);
    if (handled) ev.preventDefault();
  });

  loginEls.forEach(function (id, i) {
    $(id).addEventListener('click', function () {
      focusLogin(i);
      if (id === 'btn-login') submitLogin();
    });
    $(id).addEventListener('keydown', function (ev) {
      if (ev.keyCode !== KEY.OK || id === 'btn-login') return;
      ev.stopPropagation();
      if (S.keyboardOpen) {
        // "Enter" do teclado virtual: vai para o próximo campo
        ev.preventDefault();
        focusLogin(i + 1);
      }
      // Teclado fechado: deixa o OK seguir o padrão da TV, que abre o teclado.
    });
  });

  // A TV avisa quando o teclado virtual abre ou fecha.
  document.addEventListener('keyboardStateChange', function (ev) {
    S.keyboardOpen = !!(ev.detail && ev.detail.visibility);
  });

  // -------------------------------------------------------------- INÍCIO ---

  var saved = null;
  try { saved = JSON.parse(localStorage.getItem(STORAGE_KEY) || 'null'); } catch (e) { saved = null; }
  if (saved && saved.server) {
    $('in-server').value = saved.server;
    $('in-user').value = saved.username;
    $('in-pass').value = saved.password;
    S.account = saved;
    setLoading(true);
    doLoginRequest().then(function () { setLoading(false); openHome(); })
      .catch(function (err) {
        setLoading(false);
        show('login');
        focusLogin(3);
        $('login-error').textContent = err.message;
      });
  } else {
    show('login');
    focusLogin(0);
  }
})();
