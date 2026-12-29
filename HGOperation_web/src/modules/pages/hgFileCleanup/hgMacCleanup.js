const scanForm = document.querySelector('#hg-scan');
const startButton = document.querySelector('#hg-start');
const taskStatus = document.querySelector('#hg-task-status');
const reportBox = document.querySelector('.hg-report');
const reportText = document.querySelector('#hg-report');
const candidates = document.querySelector('#hg-candidates');
const count = document.querySelector('#hg-count');
const deleteButton = document.querySelector('#hg-delete');
const confirmDialog = document.querySelector('#hg-confirm');
const confirmation = document.querySelector('#hg-confirm-form');
const categories = { cache: '缓存 / 日志', review: '重要缓存 · 需核实', data: '应用数据 · 需核实', download: '安装包 · 需核实' };
let cleanupMode;
let plan;

function taskMessage(text, error = false) {
  taskStatus.textContent = text;
  taskStatus.classList.toggle('hg-error', error);
}

function resetReport() {
  plan = null;
  reportBox.hidden = true;
  reportText.textContent = '';
  candidates.replaceChildren();
  taskMessage('');
}

function setBusy(busy) {
  for (const button of hgModes.querySelectorAll('button')) button.disabled = busy;
  for (const control of scanForm.elements) control.disabled = busy || !!control.closest('[hidden]');
}

hgInit(mode => {
  cleanupMode = mode;
  resetReport();
  for (const control of scanForm.elements) control.disabled = !!control.closest('[hidden]');
  startButton.textContent = ['uninstall', 'pods'].includes(mode) ? '预览清单' : '开始扫描';
}).then(data => {
  if (!data) return;
  const list = document.querySelector('#hg-apps');
  for (const path of data.apps) list.append(new Option(path));
});

scanForm.elements.kind.addEventListener('change', () => {
  const input = scanForm.elements.name;
  const bundle = scanForm.elements.kind.value === 'bundle';
  input.value = '';
  input.placeholder = bundle ? '例如 com.example.app' : '选择应用或输入名称';
  if (bundle) input.removeAttribute('list');
  else input.setAttribute('list', 'hg-apps');
});
scanForm.addEventListener('input', resetReport);
scanForm.addEventListener('click', event => {
  if (event.target.dataset.days === undefined) return;
  scanForm.querySelector('[data-panel="junk"] input').value = event.target.dataset.days;
  resetReport();
});

function selectedItems() {
  return Array.from(candidates.querySelectorAll('input:checked'), input => plan.items[Number(input.value)]);
}

function updateSelection() {
  const items = selectedItems();
  const size = items.reduce((total, item) => total + item.size, 0);
  count.textContent = `${plan.items.length} 项 · 已选 ${items.length} 项（${(size / 1024).toFixed(1)} MB）`;
  deleteButton.disabled = !items.length || items.length > 500;
}

function showCandidates() {
  for (const item of plan.items) {
    const row = document.createElement('label');
    const checkbox = document.createElement('input');
    checkbox.type = 'checkbox';
    checkbox.disabled = !item.selectable;
    checkbox.value = item.id;
    const info = document.createElement('span');
    const path = document.createElement('strong');
    path.textContent = item.path;
    const details = document.createElement('small');
    details.textContent = `${categories[item.category]} · ${(item.size / 1024).toFixed(1)} MB`;
    info.append(path, details);
    row.append(checkbox, info);
    candidates.append(row);
  }
  updateSelection();
}

candidates.addEventListener('change', updateSelection);
async function readPreview(response) {
  const fields = (await response.text()).split('\0');
  const id = response.headers.get('X-HG-Plan');
  const count = Number(response.headers.get('X-HG-Count'));
  const magpie = response.headers.get('X-HG-Magpie') === '1';
  if (cleanupMode !== 'junk') {
    const report = fields[0].replace(/^报告路径：.*$/m, '');
    return { id, count: ['files', 'folders'].includes(cleanupMode) ? undefined : count, magpie, report };
  }
  if (fields.pop() !== '' || fields.length % 4 !== 0) throw new Error('扫描结果不完整，请重新扫描。');
  const items = [];
  for (let i = 0; i < fields.length; i += 4) {
    const [category, size, path] = fields.slice(i, i + 3);
    const selectable = category === 'cache' && !/[\x00-\x1f\ufffd]/.test(path);
    items.push({ id: items.length, category, size: Number(size), path, selectable });
  }
  return { id, count, items, report: '' };
}

scanForm.addEventListener('submit', async event => {
  event.preventDefault();
  resetReport();
  const input = Object.fromEntries(new FormData(scanForm));
  setBusy(true);
  taskMessage('正在扫描，请稍候…');
  try {
    const response = await hgRequest('cleanup/preview', { type: cleanupMode, ...input });
    plan = await readPreview(response);
    reportBox.hidden = false;
    reportText.textContent = plan.report;
    deleteButton.hidden = !plan.id;
    deleteButton.disabled = !plan.id;
    if (cleanupMode === 'junk') {
      showCandidates();
      taskMessage(plan.items.length ? '勾选要清理的项目，清理前请退出相关应用。' : '当前范围内没有找到候选项目。');
    } else {
      count.textContent = plan.count === undefined ? '扫描结果' : `待清理 ${plan.count} 项`;
      taskMessage(plan.id ? '请核对路径。清单有效期为 10 分钟。' : '只读扫描完成。');
    }
  } catch (error) {
    taskMessage(error.message, true);
  } finally {
    setBusy(false);
  }
});

document.querySelector('#hg-save').addEventListener('click', () => {
  const report = reportText.textContent || plan.items.map(item => `${categories[item.category]} · ${item.size} KB · ${item.path}`).join('\n');
  const link = document.createElement('a');
  link.href = URL.createObjectURL(new Blob([report], { type: 'text/plain;charset=utf-8' }));
  link.download = `${cleanupMode}-report.txt`;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 1000);
});

deleteButton.addEventListener('click', () => {
  confirmation.reset();
  document.querySelector('#hg-magpie').hidden = !plan.magpie;
  document.querySelector('#hg-targets').textContent = cleanupMode === 'junk'
    ? selectedItems().map(item => item.path).join('\n') : plan.report;
  confirmDialog.showModal();
});
document.querySelector('#hg-cancel').addEventListener('click', () => confirmDialog.close());
confirmation.addEventListener('submit', async event => {
  event.preventDefault();
  const input = { id: plan.id, selected: selectedItems().map(item => item.id), confirmation: confirmation.elements.confirmation.value };
  confirmDialog.close();
  resetReport();
  setBusy(true);
  taskMessage('正在执行并复查清单…');
  try {
    const response = await hgRequest('cleanup/execute', input);
    reportText.textContent = (await response.text()).replace(/^报告路径：.*$/m, '').trim();
    taskMessage('操作完成，请查看执行报告。');
  } catch (error) {
    reportText.textContent = error.message;
    taskMessage('清理未完整执行，请查看报告并重新扫描。', true);
  } finally {
    reportBox.hidden = false;
    deleteButton.hidden = true;
    count.textContent = '执行报告';
    setBusy(false);
  }
});
