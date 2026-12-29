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

  fileInput.addEventListener('change', () => select(Array.from(fileInput.files)));
  dropZone.addEventListener('dragover', event => {
    event.preventDefault();
    dropZone.classList.add('hg-dragging');
  });
  dropZone.addEventListener('dragleave', () => dropZone.classList.remove('hg-dragging'));
  dropZone.addEventListener('drop', event => {
    event.preventDefault();
    dropZone.classList.remove('hg-dragging');
    select(Array.from(event.dataTransfer.files));
  });
}
