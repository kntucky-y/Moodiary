// Shares the app's saved theme, and runs in <head> so the page never flashes.
(function () {
  var KEY = 'flutter.app_theme_mode';
  var root = document.documentElement;
  var saved = null;
  try { saved = JSON.parse(localStorage.getItem(KEY)); } catch (e) {}
  // The app follows the device until someone picks a theme, so these pages do too.
  var dark = saved === 'dark' ||
    (saved !== 'light' && window.matchMedia('(prefers-color-scheme: dark)').matches);
  function apply() { root.dataset.theme = dark ? 'dark' : 'light'; }
  apply();
  document.addEventListener('DOMContentLoaded', function () {
    document.getElementById('theme').addEventListener('click', function () {
      dark = !dark;
      apply();
      localStorage.setItem(KEY, JSON.stringify(dark ? 'dark' : 'light'));
    });
  });
})();
