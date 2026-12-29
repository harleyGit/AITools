const results = document.querySelector('section');
const tableBody = document.querySelector('tbody');
const summary = document.querySelector('#hg-summary');
const removeButton = document.querySelector('#hg-remove');
let entries = [];

async function sameContent(first, second) {
  // 分块读取，避免同时将两个大文件完整载入内存。
  const chunkSize = 1024 * 1024;
  for (let offset = 0; offset < first.size; offset += chunkSize) {
    const end = offset + chunkSize;
    const left = new Uint8Array(await first.slice(offset, end).arrayBuffer());
    const right = new Uint8Array(await second.slice(offset, end).arrayBuffer());
    if (left.some((byte, index) => byte !== right[index])) return false;
  }
  return true;
}

async function inspectFiles(files) {
  const groups = new Map();
  const inspected = [];
  for (const file of files) {
    const candidates = groups.get(file.size) || [];
    let status = file.size ? '保留' : '空文件';
    for (const candidate of candidates) {
      if (await sameContent(file, candidate)) {
        status = '重复';
        break;
      }
    }
    if (status === '保留') {
      candidates.push(file);
      groups.set(file.size, candidates);
    }
    inspected.push({ file, status });
  }
  return inspected;
}

function showFiles(files) {
  for (const entry of entries) URL.revokeObjectURL(entry.url);
  entries = files;
  tableBody.replaceChildren();
  let removable = 0;
  for (const entry of entries) {
    const { file, status } = entry;
    const row = tableBody.insertRow();
    row.insertCell().textContent = file.name;
    row.insertCell().textContent = `${file.size.toLocaleString('zh-CN')} B`;
    row.insertCell().textContent = status;
    if (status !== '保留') {
      row.classList.add('hg-removable');
      removable++;
    }
    const download = document.createElement('a');
    entry.url = URL.createObjectURL(file);
    download.href = entry.url;
    download.download = file.name;
    download.textContent = '下载';
    row.insertCell().append(download);
  }
  summary.textContent = `${entries.length} 个文件，${removable} 个可移除`;
  removeButton.disabled = removable === 0;
  results.hidden = entries.length === 0;
  hgStatus('');
}

hgSelectFiles(async files => showFiles(await inspectFiles(files)));
removeButton.addEventListener('click', () => showFiles(entries.filter(entry => entry.status === '保留')));
document.querySelector('#hg-clear').addEventListener('click', () => showFiles([]));
