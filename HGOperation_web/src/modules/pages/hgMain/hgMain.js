const pages = document.querySelectorAll('main iframe');
const menuLinks = document.querySelectorAll('hg-menu a');

function showPage() {
  const selected = Array.from(pages).find(page => `#${page.id}` === location.hash) || pages[0];
  for (const page of pages) {
    page.hidden = page !== selected;
  }
  for (const link of menuLinks) {
    if (link.hash === `#${selected.id}`) {
      link.setAttribute('aria-current', 'page');
    } else {
      link.removeAttribute('aria-current');
    }
  }
  document.title = `${selected.title} · HG 工具箱`;
}

window.addEventListener('hashchange', showPage);
showPage();
