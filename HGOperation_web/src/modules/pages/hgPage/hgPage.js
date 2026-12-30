const dropZone = document.querySelector('.hg-drop');
const fileInput = dropZone.querySelector('input');
const statusMessage = document.querySelector('.hg-status');

function hgStatus(message, isError = false) {
  statusMessage.textContent = message;
  statusMessage.classList.toggle('hg-error', isError);
}

function hgSelectFiles(processFiles) {
  async function select(files) {
    if (!files.length || fileInput.disabled) return;
    fileInput.disabled = true;
    hgStatus('正在处理…');
    try {
      await processFiles(files);
    } catch {
      hgStatus('无法读取所选文件，请检查文件后重试。', true);
    } finally {
      fileInput.value = '';
      fileInput.disabled = false;
    }
  }

  hgPicker(dropZone, select);
}

function hgPicker(zone, select) {
  const input = zone.querySelector('input');
  input.addEventListener('change', () => select(Array.from(input.files)));
  zone.addEventListener('dragover', event => {
    event.preventDefault();
    zone.classList.add('hg-dragging');
  });
  zone.addEventListener('dragleave', () => zone.classList.remove('hg-dragging'));
  zone.addEventListener('drop', event => {
    event.preventDefault();
    zone.classList.remove('hg-dragging');
    if (!input.disabled) select(Array.from(event.dataTransfer.files));
  });
}

const hgModes = document.querySelector('.hg-modes');
let hgSession;

function hgSwitch(mode) {
  for (const button of hgModes.querySelectorAll('button')) {
    button.setAttribute('aria-pressed', String(button.dataset.mode === mode));
  }
  for (const panel of document.querySelectorAll('[data-panel]')) {
    panel.hidden = !panel.dataset.panel.split(' ').includes(mode);
  }
}

async function hgInit(changeMode) {
  const notice = document.querySelector('.hg-notice');
  const buttons = hgModes.querySelectorAll('button');
  function select(mode) {
    hgSwitch(mode);
    changeMode(mode);
  }
  hgModes.addEventListener('click', event => {
    if (event.target.dataset.mode) select(event.target.dataset.mode);
  });
  if (location.protocol === 'file:') {
    notice.hidden = false;
    select('local');
    return;
  }
  try {
    const response = await fetch('/api/session', { headers: { 'X-HG-Client': 'web' } });
    hgSession = response.headers.get('X-HG-Session');
    if (!response.ok || !hgSession) throw new Error();
    window.hgSessionReady = true;
    window.dispatchEvent(new Event('hg-session-ready'));
    const apps = (await response.text()).split('\0').filter(Boolean).sort((a, b) => a.localeCompare(b, 'zh-CN'));
    for (const button of buttons) button.disabled = false;
    select(buttons[0].dataset.mode);
    return { apps };
  } catch {
    notice.hidden = false;
    select('local');
  }
}

async function hgRequest(path, input) {
  const headers = { 'X-HG-Session': hgSession };
  if (input instanceof FormData) {
    const files = [];
    const options = {};
    for (const [key, value] of input) {
      if (value instanceof File) {
        if (value.size) files.push(value);
      } else {
        options[key] = value;
      }
    }
    // 首行描述文件边界，后面按列表顺序传输原始字节，避免用文件名或分隔符拆分二进制内容。
    options.files = files.map(file => ({ size: file.size, ext: file.name.split('.').pop().toLowerCase() }));
    input = new Blob([JSON.stringify(options), '\n', ...files], { type: 'application/octet-stream' });
  } else {
    headers['Content-Type'] = 'application/json';
    input = JSON.stringify(input);
  }
  const response = await fetch(`/api/${path}`, { method: 'POST', headers, body: input });
  if (!response.ok) throw new Error(await response.text());
  return response;
}
