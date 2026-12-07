/*
 * Xtream Player para TVs LG (webOS) e Samsung (Tizen).
 * Mesmo comportamento do app Android: login com servidor, usuário e
 * senha, categorias, busca, player com troca de canal e guia (EPG).
 * Escrito sem bibliotecas e sem sintaxe muito nova, para rodar nos
 * navegadores das TVs (webOS 5 = Chromium 68, Tizen 6 = Chromium 76).
 */
(function () {
  'use strict';

  // Aceita "host:porta", "http://host:porta/" etc. e devolve "http://host:porta".
  function normalizeServer(input) {
    var v = String(input || '').trim();
    if (!/^https?:\/\//i.test(v)) v = 'http://' + v;
    return v.replace(/\/+$/, '');
  }
  var STORAGE_KEY = 'xtream_account';

  // ---------- Teclas do controle ----------
  var KEY = {
    LEFT: 37, UP: 38, RIGHT: 39, DOWN: 40, ENTER: 13,
    BACK_WEBOS: 461, BACK_TIZEN: 10009, ESC: 27,
    CH_UP: 427, CH_DOWN: 428, PAGE_UP: 33, PAGE_DOWN: 34,
    INFO: 457, TIZEN_DONE: 65376
  };
  function isBack(k) { return k === KEY.BACK_WEBOS || k === KEY.BACK_TIZEN || k === KEY.ESC; }

  // Samsung: as teclas de canal só chegam ao app se forem registradas.
  try {
    if (window.tizen && tizen.tvinputdevice) {
      ['ChannelUp', 'ChannelDown', 'Info', 'MediaPlayPause'].forEach(function (k) {
        try { tizen.tvinputdevice.registerKey(k); } catch (e) { /* ignora */ }
      });
    }
  } catch (e) { /* não é Tizen */ }

  // ---------- Manter a tela ligada durante o vídeo ----------
  var APP_ID = 'br.com.tropicotelecom.xtreamplayerfree';
  var keepAwake = false;
  var webosSaverBridge = null;

  function lunaCall(uri, params, cb) {
    var bridge = new PalmServiceBridge();
    bridge.onservicecallback = function (msg) {
      try { if (cb) cb(JSON.parse(msg)); } catch (e) {}
    };
    bridge.call(uri, JSON.stringify(params || {}));
    return bridge;
  }

  // LG: a TV pergunta antes de ligar a proteção de tela; respondemos "não"
  // enquanto o player estiver aberto.
  function setupWebosScreenSaver() {
    if (webosSaverBridge || typeof PalmServiceBridge === 'undefined') return;
    try {
      webosSaverBridge = lunaCall('luna://com.webos.service.tvpower/power/registerScreenSaverRequest',
        { subscribe: true, clientName: APP_ID }, function (res) {
          if (!res || res.state !== 'Active') return;
          lunaCall('luna://com.webos.service.tvpower/power/responseScreenSaverRequest',
            { clientName: APP_ID, ack: !keepAwake, timestamp: res.timestamp });
        });
    } catch (e) { webosSaverBridge = null; }
  }

  function setKeepAwake(on) {
    keepAwake = on;
    // Samsung (Tizen)
    try {
      if (window.webapis && webapis.appcommon) {
        var st = webapis.appcommon.AppCommonScreenSaverState;
        webapis.appcommon.setScreenSaver(on ? st.SCREEN_SAVER_OFF : st.SCREEN_SAVER_ON);
      }
    } catch (e) {}
    // LG (webOS)
    if (on) setupWebosScreenSaver();
  }

  function exitApp() {
    try { if (window.tizen) { tizen.application.getCurrentApplication().exit(); return; } } catch (e) {}
    try { if (window.webOS && webOS.platformBack) { webOS.platformBack(); return; } } catch (e) {}
    window.close();
  }

  // ---------- Utilidades ----------
  function $(id) { return document.getElementById(id); }
  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function hhmm(d) { return pad(d.getHours()) + ':' + pad(d.getMinutes()); }
  function ddmmyyyy(d) { return pad(d.getDate()) + '/' + pad(d.getMonth() + 1) + '/' + d.getFullYear(); }
  function b64(s) {
    if (!s) return '';
    try { return decodeURIComponent(escape(atob(s))).trim(); } catch (e) { return String(s); }
  }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c];
    });
  }
  function show(id) {
    ['login', 'home', 'player'].forEach(function (s) { $(s).classList.toggle('hidden', s !== id); });
    state.screen = id;
  }

  // ---------- API Xtream ----------
  function apiGet(params) {
    return new Promise(function (resolve, reject) {
      var q = 'username=' + encodeURIComponent(state.account.username) +
              '&password=' + encodeURIComponent(state.account.password);
      Object.keys(params || {}).forEach(function (k) {
        q += '&' + k + '=' + encodeURIComponent(params[k]);
      });
      var xhr = new XMLHttpRequest();
      xhr.open('GET', state.account.server + '/player_api.php?' + q, true);
      xhr.timeout = 25000;
      xhr.onload = function () {
        if (xhr.status !== 200) { reject(new Error('O servidor respondeu com erro ' + xhr.status + '.')); return; }
        try { resolve(JSON.parse(xhr.responseText)); }
        catch (e) { reject(new Error('Resposta inválida do servidor.')); }
      };
      xhr.ontimeout = function () { reject(new Error('O servidor demorou demais para responder.')); };
      xhr.onerror = function () { reject(new Error('Não foi possível conectar ao servidor.')); };
      xhr.send();
    });
  }

  function login(account) {
    state.account = account;
    return apiGet({}).then(function (data) {
      if (!data || typeof data.user_info !== 'object') throw new Error('Servidor não respondeu como Xtream Codes.');
      var ui = data.user_info;
      if (String(ui.auth) !== '1') throw new Error('Usuário ou senha inválidos.');
      var st = String(ui.status || '');
      if (st && st.toLowerCase() !== 'active') throw new Error('Conta com status: ' + st + '.');
      state.userInfo = ui;
      // Nas TVs o player nativo lida melhor com HLS (m3u8); .ts fica de reserva.
      var formats = Array.isArray(ui.allowed_output_formats) ? ui.allowed_output_formats.map(String) : [];
      state.formats = [];
      if (formats.length === 0 || formats.indexOf('m3u8') >= 0) state.formats.push('m3u8');
      if (formats.length === 0 || formats.indexOf('ts') >= 0) state.formats.push('ts');
      if (state.formats.length === 0) state.formats = ['m3u8', 'ts'];
    });
  }

  function parseChannel(j) {
    var id = parseInt(j.stream_id, 10);
    if (isNaN(id)) return null;
    var num = parseInt(j.num, 10);
    return {
      id: id,
      num: isNaN(num) ? null : num,
      name: String(j.name || ('Canal ' + id)).trim(),
      icon: String(j.stream_icon || '').trim()
    };
  }

  var channelCache = {};
  function getChannels(catId) {
    if (channelCache[catId]) return Promise.resolve(channelCache[catId]);
    var p = { action: 'get_live_streams' };
    if (catId) p.category_id = catId;
    return apiGet(p).then(function (data) {
      var list = Array.isArray(data) ? data.map(parseChannel).filter(Boolean) : [];
      channelCache[catId] = list;
      return list;
    });
  }

  function getEpg(streamId) {
    return apiGet({ action: 'get_short_epg', stream_id: streamId, limit: 4 }).then(function (data) {
      var now = Date.now();
      var list = (data && Array.isArray(data.epg_listings)) ? data.epg_listings : [];
      return list.map(function (e) {
        var s = parseInt(e.start_timestamp, 10), t = parseInt(e.stop_timestamp, 10);
        if (isNaN(s) || isNaN(t)) return null;
        return { title: b64(e.title), start: new Date(s * 1000), end: new Date(t * 1000) };
      }).filter(function (e) { return e && e.end.getTime() > now; })
        .sort(function (a, b) { return a.start - b.start; });
    });
  }

  function streamUrl(ch, fmt) {
    return state.account.server + '/live/' + encodeURIComponent(state.account.username) + '/' +
      encodeURIComponent(state.account.password) + '/' + ch.id + '.' + fmt;
  }

  // ---------- Estado ----------
  var state = {
    screen: 'login',
    account: null,
    userInfo: {},
    formats: ['m3u8', 'ts'],
    categories: [],
    catIndex: 0,      // categoria com foco
    catActive: 0,     // categoria aberta
    allChannels: [],  // canais da categoria aberta
    channels: [],     // após a busca
    chanIndex: 0,
    zone: 'cats',     // cats | chans | search | logout
    loginFocus: 0,    // 0 servidor, 1 usuário, 2 senha, 3 botão
    playIndex: 0,
    fmtIndex: 0
  };

  // ================= LOGIN =================
  var loginEls = [$('in-server'), $('in-user'), $('in-pass'), $('btn-login')];

  function focusLogin(i) {
    state.loginFocus = Math.max(0, Math.min(3, i));
    loginEls.forEach(function (el, n) { el.classList.toggle('focus', n === state.loginFocus); });
    loginEls[state.loginFocus].focus();
  }

  function doLogin() {
    var srv = $('in-server').value.trim(), u = $('in-user').value.trim(), p = $('in-pass').value;
    if (!srv || !u || !p) { $('login-error').textContent = 'Preencha servidor, usuário e senha.'; return; }
    $('login-error').textContent = '';
    $('btn-login').textContent = 'Entrando...';
    $('btn-login').disabled = true;
    login({ server: normalizeServer(srv), username: u, password: p }).then(function () {
      try { localStorage.setItem(STORAGE_KEY, JSON.stringify(state.account)); } catch (e) {}
      openHome();
    }).catch(function (e) {
      $('login-error').textContent = e.message;
      focusLogin(3);
    }).then(function () {
      $('btn-login').textContent = 'Entrar';
      $('btn-login').disabled = false;
    });
  }

  function loginKey(e) {
    var k = e.keyCode;
    if (k === KEY.DOWN) { focusLogin(state.loginFocus + 1); e.preventDefault(); }
    else if (k === KEY.UP) { focusLogin(state.loginFocus - 1); e.preventDefault(); }
    else if (k === KEY.ENTER) {
      // Nos campos, o OK é tratado pela própria TV (abre o teclado).
      if (state.loginFocus === 3) { doLogin(); e.preventDefault(); }
    } else if (k === KEY.TIZEN_DONE) {
      // Samsung: "Concluído" no teclado da tela passa para o próximo campo.
      focusLogin(state.loginFocus + 1); e.preventDefault();
    } else if (isBack(k)) {
      if (document.activeElement && document.activeElement.tagName === 'INPUT') {
        document.activeElement.blur(); loginEls[state.loginFocus].focus();
      } else { exitApp(); }
      e.preventDefault();
    }
  }
  $('btn-login').addEventListener('click', doLogin);

  // ================= HOME =================
  function visibleRows(listEl) {
    var li = document.createElement('li');
    li.textContent = 'x';
    listEl.appendChild(li);
    var h = li.offsetHeight || 64;
    listEl.removeChild(li);
    return Math.max(3, Math.floor(listEl.clientHeight / h));
  }

  // Desenha só as linhas visíveis (listas de milhares de canais ficam leves).
  function renderWindow(listEl, items, index, focused, active, rowFn) {
    var rows = visibleRows(listEl);
    var top = listEl._top || 0;
    if (index < top) top = index;
    if (index >= top + rows) top = index - rows + 1;
    top = Math.max(0, Math.min(top, Math.max(0, items.length - rows)));
    listEl._top = top;
    var html = '';
    for (var i = top; i < Math.min(items.length, top + rows); i++) {
      var cls = [];
      if (i === index && focused) cls.push('focus');
      if (i === active) cls.push('selected');
      html += '<li class="' + cls.join(' ') + '">' + rowFn(items[i], i) + '</li>';
    }
    listEl.innerHTML = html;
  }

  function renderCats() {
    renderWindow($('cat-list'), state.categories, state.catIndex,
      state.zone === 'cats', state.catActive,
      function (c) { return '<span class="name">' + esc(c.name) + '</span>'; });
  }

  function renderChans() {
    renderWindow($('chan-list'), state.channels, state.chanIndex,
      state.zone === 'chans', -1,
      function (c) {
        var img = c.icon
          ? '<img src="' + esc(c.icon) + '" onerror="this.style.visibility=\'hidden\'">'
          : '<span class="noimg"></span>';
        return '<span class="num">' + (c.num == null ? '' : c.num) + '</span>' + img +
          '<span class="name">' + esc(c.name) + '</span>';
      });
  }

  function renderZone() {
    $('btn-logout').classList.toggle('focus', state.zone === 'logout');
    $('in-search').classList.toggle('focus', state.zone === 'search');
    if (state.zone === 'search') $('in-search').focus();
    else if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
    renderCats();
    renderChans();
  }

  function setZone(z) { state.zone = z; renderZone(); }

  function applySearch() {
    var q = $('in-search').value.trim().toLowerCase();
    state.channels = q
      ? state.allChannels.filter(function (c) { return c.name.toLowerCase().indexOf(q) >= 0; })
      : state.allChannels;
    state.chanIndex = 0;
    $('chan-list')._top = 0;
    var n = state.channels.length;
    $('chan-status').textContent = n + (n === 1 ? ' canal' : ' canais') + (q ? (n === 1 ? ' encontrado' : ' encontrados') : '');
    renderChans();
  }
  $('in-search').addEventListener('input', applySearch);

  function openCategory(i, thenFocusChannels) {
    state.catActive = i;
    var cat = state.categories[i];
    $('chan-status').textContent = 'Carregando canais...';
    $('chan-list').innerHTML = '';
    $('in-search').value = '';
    $('in-search').placeholder = 'Buscar em ' + cat.name;
    renderCats();
    getChannels(cat.id).then(function (list) {
      if (state.catActive !== i) return;
      state.allChannels = list;
      applySearch();
      if (thenFocusChannels && list.length) setZone('chans');
    }).catch(function (e) {
      $('chan-status').textContent = e.message + ' (OK na categoria para tentar de novo)';
    });
  }

  function openHome() {
    show('home');
    var exp = parseInt(state.userInfo.exp_date, 10);
    $('account-info').textContent = 'Usuário: ' + state.account.username +
      (isNaN(exp) ? '' : '  ·  Vence em ' + ddmmyyyy(new Date(exp * 1000)));
    state.zone = 'cats';
    $('cat-list').innerHTML = '<li>Carregando...</li>';
    apiGet({ action: 'get_live_categories' }).then(function (data) {
      var cats = Array.isArray(data) ? data.map(function (c) {
        return { id: String(c.category_id), name: String(c.category_name || '').trim() };
      }) : [];
      state.categories = [{ id: '', name: 'Todos os canais' }].concat(cats);
      state.catIndex = 0;
      renderZone();
      openCategory(0, false);
    }).catch(function (e) {
      $('cat-list').innerHTML = '<li>' + esc(e.message) + '</li>';
    });
  }

  function logout() {
    try { localStorage.removeItem(STORAGE_KEY); } catch (e) {}
    channelCache = {};
    $('in-pass').value = '';
    show('login');
    focusLogin(0);
  }
  $('btn-logout').addEventListener('click', logout);

  function homeKey(e) {
    var k = e.keyCode, z = state.zone;
    var handled = true;

    if (isBack(k)) {
      if (z === 'search') setZone('chans');
      else if (z === 'chans') setZone('cats');
      else exitApp();
    } else if (z === 'cats') {
      if (k === KEY.UP) {
        if (state.catIndex > 0) { state.catIndex--; renderCats(); } else setZone('logout');
      } else if (k === KEY.DOWN) {
        if (state.catIndex < state.categories.length - 1) { state.catIndex++; renderCats(); }
      } else if (k === KEY.PAGE_DOWN || k === KEY.CH_DOWN) {
        state.catIndex = Math.min(state.categories.length - 1, state.catIndex + 8); renderCats();
      } else if (k === KEY.PAGE_UP || k === KEY.CH_UP) {
        state.catIndex = Math.max(0, state.catIndex - 8); renderCats();
      } else if (k === KEY.ENTER) {
        openCategory(state.catIndex, true);
      } else if (k === KEY.RIGHT) {
        if (state.catIndex !== state.catActive) openCategory(state.catIndex, true);
        else if (state.channels.length) setZone('chans');
        else setZone('search');
      } else handled = false;
    } else if (z === 'chans') {
      if (k === KEY.UP) {
        if (state.chanIndex > 0) { state.chanIndex--; renderChans(); } else setZone('search');
      } else if (k === KEY.DOWN) {
        if (state.chanIndex < state.channels.length - 1) { state.chanIndex++; renderChans(); }
      } else if (k === KEY.PAGE_DOWN || k === KEY.CH_DOWN) {
        state.chanIndex = Math.min(state.channels.length - 1, state.chanIndex + 10); renderChans();
      } else if (k === KEY.PAGE_UP || k === KEY.CH_UP) {
        state.chanIndex = Math.max(0, state.chanIndex - 10); renderChans();
      } else if (k === KEY.LEFT) {
        state.catIndex = state.catActive; setZone('cats');
      } else if (k === KEY.ENTER) {
        if (state.channels.length) openPlayer(state.chanIndex);
      } else handled = false;
    } else if (z === 'search') {
      // Setas esquerda/direita ficam para o cursor do texto.
      if (k === KEY.DOWN) { if (state.channels.length) setZone('chans'); }
      else if (k === KEY.UP) setZone('logout');
      else if (k === KEY.LEFT && $('in-search').selectionStart === 0) setZone('cats');
      else handled = false; // OK abre o teclado da TV
    } else if (z === 'logout') {
      if (k === KEY.DOWN) setZone('cats');
      else if (k === KEY.RIGHT) setZone('search');
      else if (k === KEY.ENTER) logout();
      else handled = false;
    }
    if (handled) e.preventDefault();
  }

  // ================= PLAYER =================
  var video = $('video');
  var overlayTimer = null;
  var epgTimer = null;

  function showOverlay() {
    $('overlay').classList.remove('off');
    clearTimeout(overlayTimer);
    overlayTimer = setTimeout(function () { $('overlay').classList.add('off'); }, 5000);
  }
  function toggleOverlay() {
    if ($('overlay').classList.contains('off')) showOverlay();
    else { clearTimeout(overlayTimer); $('overlay').classList.add('off'); }
  }

  function setSpinner(on) { $('spinner').classList.toggle('hidden', !on); }
  function setPlayerError(msg) {
    $('player-error').textContent = msg || '';
    $('player-error').classList.toggle('hidden', !msg);
  }

  function renderInfo(ch, epg) {
    $('ov-name').textContent = (ch.num == null ? '' : ch.num + '  ') + ch.name;
    if (ch.icon) { $('ov-logo').src = ch.icon; $('ov-logo').style.visibility = 'visible'; }
    else $('ov-logo').style.visibility = 'hidden';
    var now = null, next = null, t = Date.now();
    (epg || []).forEach(function (e) {
      if (!now && e.start.getTime() <= t && e.end.getTime() > t) now = e;
      else if (e.start.getTime() > t && !next) next = e;
    });
    if (now) {
      $('ov-now').textContent = hhmm(now.start) + ' – ' + hhmm(now.end) + '   ' + now.title;
      var p = (t - now.start) / (now.end - now.start);
      $('ov-progress').style.width = Math.round(Math.max(0, Math.min(1, p)) * 100) + '%';
    } else {
      $('ov-now').textContent = epg ? 'Sem informação de programação' : '';
      $('ov-progress').style.width = '0';
    }
    $('ov-next').textContent = next ? 'A seguir: ' + hhmm(next.start) + '  ' + next.title : '';
  }

  function playCurrent() {
    var ch = state.channels[state.playIndex];
    if (!ch) return;
    lastTime = -1; stalledSecs = 0; retries = 0;
    setPlayerError('');
    setSpinner(true);
    renderInfo(ch, null);
    showOverlay();
    video.src = streamUrl(ch, state.formats[state.fmtIndex]);
    video.load();
    var pr = video.play();
    if (pr && pr.catch) pr.catch(function () { /* autoplay já trata */ });

    clearTimeout(epgTimer);
    var wanted = ch.id;
    // Pequeno atraso para não pedir guia a cada canal ao zapear rápido.
    epgTimer = setTimeout(function () {
      getEpg(ch.id).then(function (epg) {
        if (state.screen === 'player' && state.channels[state.playIndex].id === wanted) renderInfo(ch, epg);
      }).catch(function () {});
    }, 600);
  }

  video.addEventListener('playing', function () { setSpinner(false); setPlayerError(''); });
  video.addEventListener('waiting', function () { setSpinner(true); });
  video.addEventListener('error', function () {
    if (state.screen !== 'player') return;
    // Tenta o outro formato (m3u8 <-> ts) antes de desistir.
    if (state.fmtIndex < state.formats.length - 1) {
      state.fmtIndex++;
      playCurrent();
      return;
    }
    setSpinner(false);
    setPlayerError('Não foi possível reproduzir este canal.');
  });

  // Vigia: se a imagem parar (fim do loop do canal, queda de conexão),
  // reconecta sozinho em vez de ficar na tela preta.
  var lastTime = -1, stalledSecs = 0, retries = 0;
  function reconnect() {
    if (retries >= 5) {
      setSpinner(false);
      setPlayerError('O canal parou de responder.');
      return;
    }
    retries++;
    stalledSecs = 0;
    var ch = state.channels[state.playIndex];
    video.src = streamUrl(ch, state.formats[state.fmtIndex]);
    video.load();
    var pr = video.play();
    if (pr && pr.catch) pr.catch(function () {});
  }
  video.addEventListener('ended', function () {
    if (state.screen === 'player') reconnect();
  });
  setInterval(function () {
    if (state.screen !== 'player' || !$('player-error').classList.contains('hidden')) return;
    var t = video.currentTime;
    if (t === lastTime) stalledSecs += 2; else { stalledSecs = 0; if (t > 10) retries = 0; }
    lastTime = t;
    if (stalledSecs >= 10) reconnect();
  }, 2000);

  function zap(delta) {
    var n = state.channels.length;
    if (n < 2) return;
    state.playIndex = ((state.playIndex + delta) % n + n) % n;
    state.fmtIndex = 0;
    playCurrent();
  }

  function openPlayer(i) {
    state.playIndex = i;
    state.fmtIndex = 0;
    show('player');
    setKeepAwake(true);
    playCurrent();
  }

  function closePlayer() {
    setKeepAwake(false);
    clearTimeout(overlayTimer);
    clearTimeout(epgTimer);
    video.pause();
    video.removeAttribute('src');
    video.load();
    setSpinner(false);
    setPlayerError('');
    show('home');
    state.chanIndex = state.playIndex; // volta com o foco no canal assistido
    setZone('chans');
  }

  function playerKey(e) {
    var k = e.keyCode;
    if (k === KEY.UP || k === KEY.CH_UP || k === KEY.PAGE_UP) zap(-1);
    else if (k === KEY.DOWN || k === KEY.CH_DOWN || k === KEY.PAGE_DOWN) zap(1);
    else if (k === KEY.ENTER || k === KEY.INFO) toggleOverlay();
    else if (k === KEY.LEFT || k === KEY.RIGHT) showOverlay();
    else if (isBack(k)) closePlayer();
    else return;
    e.preventDefault();
  }

  // ================= TECLADO GLOBAL =================
  document.addEventListener('keydown', function (e) {
    if (state.screen === 'login') loginKey(e);
    else if (state.screen === 'home') homeKey(e);
    else if (state.screen === 'player') playerKey(e);
  });

  // Celular/mouse (útil para testar no PC): clique nas listas.
  $('cat-list').addEventListener('click', function (e) {
    var li = e.target.closest('li'); if (!li) return;
    var i = ($('cat-list')._top || 0) + Array.prototype.indexOf.call(this.children, li);
    state.catIndex = i; state.zone = 'cats'; openCategory(i, true);
  });
  $('chan-list').addEventListener('click', function (e) {
    var li = e.target.closest('li'); if (!li) return;
    openPlayer(($('chan-list')._top || 0) + Array.prototype.indexOf.call(this.children, li));
  });
  $('player').addEventListener('click', function () {
    if (state.screen === 'player') toggleOverlay();
  });
  window.addEventListener('resize', function () {
    if (state.screen === 'home') renderZone();
  });

  // ================= INÍCIO =================
  var saved = null;
  try { saved = JSON.parse(localStorage.getItem(STORAGE_KEY) || 'null'); } catch (e) {}
  if (saved && saved.server && saved.username && saved.password) {
    $('in-server').value = saved.server;
    $('in-user').value = saved.username;
    login(saved).then(openHome).catch(function (e) {
      show('login');
      $('login-error').textContent = e.message;
      focusLogin(2);
    });
  } else {
    show('login');
    focusLogin(0);
  }
})();
