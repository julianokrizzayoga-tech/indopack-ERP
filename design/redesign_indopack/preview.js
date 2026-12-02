const halaman = [...document.querySelectorAll('main > section')];
const menu = [...document.querySelectorAll('nav [data-page]')];
document.addEventListener('click', (event) => {
  const tombol = event.target.closest('button[data-page]');
  if (!tombol) return;
  const tujuan = halaman.find((bagian) => bagian.id === tombol.dataset.page);
  if (!tujuan) return;
  for (const bagian of halaman) bagian.hidden = bagian !== tujuan;
  for (const item of menu) {
    if (item.dataset.page === tujuan.id) item.setAttribute('aria-current', 'page');
    else item.removeAttribute('aria-current');
  }
  tujuan.querySelector('h1').focus();
});
