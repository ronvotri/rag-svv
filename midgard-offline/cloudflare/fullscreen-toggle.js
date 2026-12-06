/* Fullscreen and landscape control for the original Godot Web client.
 * Browser orientation locks need fullscreen and a user gesture; iOS and some
 * Zalo in-app browsers do not expose the Screen Orientation lock API.
 */
(() => {
  'use strict';

  const init = () => {
    if (document.getElementById('svv-fullscreen')) return;
    const button = document.createElement('button');
    button.id = 'svv-fullscreen';
    button.type = 'button';
    button.innerHTML = '<svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9V4h5m6 0h5v5M4 15v5h5m6 0h5v-5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>';
    Object.assign(button.style, {
      position: 'fixed', top: '12px', right: '12px', zIndex: '2147483647',
      width: '46px', height: '46px', padding: '0',
      borderRadius: '11px', border: '1px solid rgba(255,255,255,.6)',
      color: '#fff', background: 'rgba(17,32,37,.86)',
      font: 'bold 26px system-ui,sans-serif', cursor: 'pointer',
      boxShadow: '0 2px 12px rgba(0,0,0,.3)',
      touchAction: 'manipulation'
    });

    const hint = document.createElement('div');
    hint.id = 'svv-landscape-hint';
    hint.setAttribute('role', 'status');
    hint.setAttribute('aria-live', 'polite');
    hint.textContent = 'Hãy xoay ngang điện thoại để chơi. Nếu máy không tự xoay, bật Tự động xoay trong cài đặt nhanh hoặc mở bằng Chrome.';
    Object.assign(hint.style, {
      position: 'fixed', left: '12px', right: '12px', bottom: '24px',
      zIndex: '2147483646', padding: '12px 18px', borderRadius: '10px',
      background: 'rgba(12,28,32,.93)', border: '1px solid rgba(255,255,255,.6)',
      color: '#fff', font: '500 15px/1.5 system-ui,sans-serif',
      textAlign: 'center', pointerEvents: 'none', display: 'none'
    });
    let attemptedLandscape = false;
    let menuAllowsFullscreen = true;
    let hasEnteredFullscreen = false;
    const mobile = () => !!(window.matchMedia && window.matchMedia('(pointer: coarse)').matches);
    // Preserve the selection-screen right lane. Outside selection, a small
    // touch-only recovery control at the top center avoids the minimap.
    const positionButton = () => {
      const touch = mobile();
      const recovery = touch && hasEnteredFullscreen && !menuAllowsFullscreen && !document.fullscreenElement;
      button.style.left = recovery ? '50%' : 'auto';
      button.style.right = recovery ? 'auto' : '12px';
      button.style.transform = recovery ? 'translateX(-50%)' : 'none';
      button.style.top = touch ? 'max(6px, env(safe-area-inset-top, 0px))' : '12px';
      button.style.width = touch ? '44px' : '46px';
      button.style.height = touch ? '44px' : '46px';
    };
    const portrait = () => window.innerHeight > window.innerWidth;
    const sync = () => {
      const enabled = !!document.fullscreenElement;
      if (enabled) hasEnteredFullscreen = true;
      positionButton();
      // The exit control belongs to Options (or browser Esc), not a
      // floating button over the minimap while the game is fullscreen.
      // Switching apps, notifications and Android navigation can end
      // browser fullscreen without leaving the running Godot adventure.
      // Never let the last HUD/menu flag hide the mobile recovery action.
      button.hidden = enabled || !(menuAllowsFullscreen || (mobile() && hasEnteredFullscreen));
      button.style.display = button.hidden ? 'none' : 'block';
      button.innerHTML = '<svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9V4h5m6 0h5v5M4 15v5h5m6 0h5v-5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>';
      button.title = 'Toàn màn hình và xoay ngang';
      button.setAttribute('aria-label', button.title);
      hint.style.display = attemptedLandscape && (menuAllowsFullscreen || hasEnteredFullscreen) && mobile() && portrait() ? 'block' : 'none';
    };
    // Keep the original selection-only behavior until a touch user has
    // actually entered fullscreen. Thereafter recover it with a real tap.
    window._svvSetFullscreenMenu = allowed => {
      menuAllowsFullscreen = allowed === true;
      sync();
    };

    // Called by the native Godot Options overlay (and browser Esc remains
    // available as a fallback). No permanent full-screen HUD button.
    window.__svvExitFullscreen = async () => {
      if (!document.fullscreenElement) return false;
      if (screen.orientation && typeof screen.orientation.unlock === 'function') {
        try { screen.orientation.unlock(); } catch (_) { /* optional */ }
      }
      try { await document.exitFullscreen(); } catch (_) { return false; }
      sync();
      return true;
    };

    button.addEventListener('click', async (event) => {
      event.preventDefault();
      event.stopPropagation();
      try {
        if (document.fullscreenElement) {
          if (screen.orientation && typeof screen.orientation.unlock === 'function') {
            try { screen.orientation.unlock(); } catch (_) { /* Browser may reject. */ }
          }
          await document.exitFullscreen();
          attemptedLandscape = false;
        } else if (document.documentElement.requestFullscreen) {
          // A real tap supplies the user activation required by Android Chrome.
          await document.documentElement.requestFullscreen();
          attemptedLandscape = mobile();
          if (mobile() && screen.orientation &&
              typeof screen.orientation.lock === 'function') {
            try {
              await screen.orientation.lock('landscape');
            } catch (error) {
              console.info('Ragnarok: landscape lock unavailable; rotate manually.', error);
            }
          }
        } else {
          attemptedLandscape = mobile();
          console.info('Ragnarok: fullscreen is unavailable in this browser.');
        }
      } catch (error) {
        attemptedLandscape = mobile();
        console.warn('Ragnarok fullscreen unavailable:', error);
      }
      sync();
    });
    document.addEventListener('fullscreenchange', () => {
      if (!document.fullscreenElement) attemptedLandscape = false;
      sync();
    });
    window.addEventListener('resize', sync, { passive: true });
    window.addEventListener('focus', sync);
    window.addEventListener('pageshow', sync);
    document.addEventListener('visibilitychange', sync);
    if (screen.orientation && screen.orientation.addEventListener) {
      screen.orientation.addEventListener('change', sync);
    }
    document.body.appendChild(hint);
    document.body.appendChild(button);
    sync();
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init, { once: true });
  } else {
    init();
  }
})();
