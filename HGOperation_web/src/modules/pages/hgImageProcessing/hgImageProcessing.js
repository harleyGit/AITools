const preview = document.querySelector('#hg-preview');
const form = document.querySelector('form');
const widthInput = document.querySelector('#hg-width');
const heightOutput = document.querySelector('#hg-height');
const formatInput = document.querySelector('#hg-format');
const downloadButton = form.querySelector('button');
let image;
let fileName;

function updateHeight() {
  const width = widthInput.valueAsNumber;
  const height = Math.max(1, Math.round(width * image.naturalHeight / image.naturalWidth));
  heightOutput.value = widthInput.validity.valid ? `高度 ${height} 像素` : '';
  return height;
}

hgSelectFiles(async files => {
  const [file] = files;
  if (files.length !== 1 || !fileInput.accept.split(',').includes(file.type)) {
    hgStatus('请选择一张 PNG、JPEG 或 WebP 图片。', true);
    return;
  }
  const nextImage = new Image();
  nextImage.src = URL.createObjectURL(file);
  try {
    await nextImage.decode();
  } finally {
    URL.revokeObjectURL(nextImage.src);
  }
  image = nextImage;
  fileName = file.name;
  image.alt = '原图预览';
  preview.replaceChildren(image);
  document.querySelector('#hg-name').textContent = fileName;
  document.querySelector('#hg-original').textContent = `原图 ${image.naturalWidth} × ${image.naturalHeight} 像素`;
  widthInput.value = image.naturalWidth;
  formatInput.value = file.type.slice(6);
  updateHeight();
  document.querySelector('section').hidden = false;
  hgStatus('');
});

widthInput.addEventListener('input', updateHeight);
form.addEventListener('submit', async event => {
  event.preventDefault();
  const width = widthInput.valueAsNumber;
  const height = updateHeight();
  const format = formatInput.value;
  if (width > 16384 || height > 16384 || width * height > 32000000) {
    hgStatus('请缩小尺寸，宽高各不超过 16,384 像素，总像素不超过 3,200 万。', true);
    return;
  }
  downloadButton.disabled = true;
  hgStatus('正在生成图片…');
  try {
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const context = canvas.getContext('2d');
    if (format === 'jpeg') {
      context.fillStyle = 'white';
      context.fillRect(0, 0, width, height);
    }
    context.drawImage(image, 0, 0, width, height);
    const blob = await new Promise(resolve => canvas.toBlob(resolve, `image/${format}`, 0.92));
    if (!blob || blob.type !== `image/${format}`) {
      hgStatus('无法导出该格式，请尝试其他格式。', true);
      return;
    }
    const link = document.createElement('a');
    link.href = URL.createObjectURL(blob);
    link.download = `${fileName.replace(/\.[^.]+$/, '')}.${format}`;
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
    hgStatus('');
  } catch {
    hgStatus('图片生成失败，请缩小尺寸后重试。', true);
  } finally {
    downloadButton.disabled = false;
  }
});
