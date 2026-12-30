const mediaForm = document.querySelector('#hg-media');
const batch = document.querySelector('#hg-batch');
const order = document.querySelector('#hg-order');
const mediaStatus = document.querySelector('#hg-media-status');
const generate = document.querySelector('#hg-generate');
const output = document.querySelector('#hg-output');
const resultLink = document.querySelector('#hg-download');
const saveVideo = document.querySelector('#hg-save-video');
let videoId;
const outputPreview = document.querySelector('#hg-output-preview');
const titles = { collage: '生成拼图', pdf: '生成 PDF', video: '处理视频' };
let mediaMode;
let images = [];

function mediaMessage(text, error = false) {
  mediaStatus.textContent = text;
  mediaStatus.classList.toggle('hg-error', error);
}

function resetOutput() {
  if (resultLink.href) URL.revokeObjectURL(resultLink.href);
  resultLink.removeAttribute('href');
  videoId = null;
  saveVideo.hidden = true;
  saveVideo.disabled = false;
  saveVideo.textContent = '保存到桌面';
  outputPreview.replaceChildren();
  output.hidden = true;
  mediaMessage('');
}

function updateControls(busy = false) {
  document.querySelector('#hg-cols').hidden = mediaForm.elements.mode.value !== 'grid';
  document.querySelector('#hg-quality').hidden = mediaForm.elements.format.value !== 'jpg';
  for (const control of mediaForm.elements) {
    const row = control.closest('li');
    const atBoundary = (control.dataset.action === 'up' && row === order.firstElementChild) ||
      (control.dataset.action === 'down' && row === order.lastElementChild);
    control.disabled = busy || !!control.closest('[hidden]') || atBoundary;
  }
  for (const button of hgModes.querySelectorAll('button')) button.disabled = busy;
  generate.textContent = titles[mediaMode] || '';
  if (mediaMode === 'collage') generate.disabled = busy || images.length < 2;
  if (mediaMode === 'pdf') generate.disabled = busy || !images.length;
}

hgInit(mode => {
  mediaMode = mode;
  resetOutput();
  if (mode !== 'local') updateControls();
});

function renderImages() {
  order.replaceChildren();
  for (const [index, item] of images.entries()) {
    const row = document.createElement('li');
    const thumb = new Image();
    thumb.src = item.url;
    thumb.alt = '';
    const name = document.createElement('span');
    name.textContent = `${index + 1}. ${item.file.name}`;
    row.append(thumb, name);
    for (const [action, label] of [['up', '上移'], ['down', '下移'], ['remove', '移除']]) {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'hg-secondary';
      button.textContent = label;
      button.dataset.action = action;
      button.disabled = (action === 'up' && index === 0) || (action === 'down' && index === images.length - 1);
      row.append(button);
    }
    order.append(row);
  }
  batch.classList.toggle('hg-compact', images.length > 0);
  resetOutput();
  updateControls();
}

hgPicker(batch, files => {
  batch.querySelector('input').value = '';
  if (images.length + files.length > 24 || files.some(file => !/\.(png|jpe?g|webp|bmp|tiff?)$/i.test(file.name))) {
    mediaMessage('仅支持 PNG、JPEG、WebP、BMP 和 TIFF，最多 24 张。', true);
    return;
  }
  const total = [...images.map(item => item.file), ...files].reduce((sum, file) => sum + file.size, 0);
  if (total >= 100 * 1024 * 1024) return mediaMessage('图片总大小须小于 100 MB。', true);
  images.push(...files.map(file => ({ file, url: URL.createObjectURL(file) })));
  renderImages();
});

order.addEventListener('click', event => {
  const action = event.target.dataset.action;
  if (!action) return;
  const index = Array.from(order.children).indexOf(event.target.closest('li'));
  const [item] = images.splice(index, 1);
  if (action === 'remove') URL.revokeObjectURL(item.url);
  else images.splice(index + (action === 'up' ? -1 : 1), 0, item);
  renderImages();
});

mediaForm.addEventListener('input', event => {
  if (event.target.name === 'url') mediaForm.elements.video.value = '';
  if (event.target.name === 'video') mediaForm.elements.url.value = '';
  resetOutput();
  updateControls();
});

saveVideo.addEventListener('click', async () => {
  if (!videoId || saveVideo.disabled) return;
  saveVideo.disabled = true;
  updateControls(true);
  mediaMessage('正在保存到桌面…');
  const data = new FormData();
  data.set('type', 'save-video');
  data.set('id', videoId);
  try {
    const response = await hgRequest('media', data);
    const filename = await response.text();
    saveVideo.textContent = '已保存';
    mediaMessage(`已保存到桌面 · ${filename}`);
  } catch (error) {
    saveVideo.disabled = false;
    mediaMessage(error.message, true);
  } finally {
    updateControls();
  }
});

mediaForm.addEventListener('submit', async event => {
  event.preventDefault();
  resetOutput();
  const data = new FormData(mediaForm);
  data.set('type', mediaMode);
  if (mediaMode !== 'video') {
    for (const item of images) data.append('images', item.file);
  } else if (!data.get('url') && !data.get('video')?.size) {
    return mediaMessage('请选择本地 MP4 或输入公开 HTTPS MP4 直链、B 站视频页链接。', true);
  }
  updateControls(true);
  mediaMessage('本机脚本正在处理，请稍候…');
  try {
    const response = await hgRequest('media', data);
    const blob = await response.blob();
    videoId = response.headers.get('X-HG-Video-ID');
    if (mediaMode === 'video' && !videoId) throw new Error('未收到视频编号，请重新处理。');
    resultLink.hidden = mediaMode === 'video';
    saveVideo.hidden = mediaMode !== 'video';
    resultLink.href = URL.createObjectURL(blob);
    resultLink.download = response.headers.get('Content-Disposition').split('"')[1];
    const size = blob.size >= 1048576 ? `${(blob.size / 1048576).toFixed(2)} MB` : `${(blob.size / 1024).toFixed(1)} KB`;
    document.querySelector('#hg-output-size').textContent = `${resultLink.download} · ${size}`;
    if (mediaMode === 'collage') {
      const img = new Image();
      img.alt = '拼图预览';
      img.src = resultLink.href;
      outputPreview.append(img);
    } else if (mediaMode === 'video') {
      const video = document.createElement('video');
      video.src = resultLink.href;
      video.controls = true;
      outputPreview.append(video);
    }
    output.hidden = false;
    mediaMessage(mediaMode === 'pdf' ? `已生成 ${images.length} 页 A4 PDF。` : '处理完成。');
  } catch (error) {
    mediaMessage(error.message, true);
  } finally {
    updateControls();
  }
});
