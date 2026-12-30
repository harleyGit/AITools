import React, { useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import styles from './hgImageProcessing.module.css';
import HGTable from '../../../components/hg_table/hg_table_page.jsx';

const container = document.querySelector('#hg-results');
const formats = { png: '图片', jpg: '图片', pdf: 'PDF', mp4: '视频' };
const time = new Intl.DateTimeFormat('zh-CN', { dateStyle: 'short', timeStyle: 'medium' });

function request(type, id) {
  const data = new FormData();
  data.set('type', type);
  if (id) data.set('id', id);
  return hgRequest('media', data);
}

function sizeLabel(bytes) {
  if (bytes >= 1048576) return `${(bytes / 1048576).toFixed(2)} MB`;
  return `${(bytes / 1024).toFixed(1)} KB`;
}

function Thumbnail({ item, onPreview }) {
  const [url, setUrl] = useState('');
  useEffect(() => {
    let active = true;
    let objectUrl;
    request('thumbnail', item.id).then(response => response.blob()).then(blob => {
      if (!active) return;
      objectUrl = URL.createObjectURL(blob);
      setUrl(objectUrl);
    }).catch(() => { if (active) setUrl(null); });
    return () => {
      active = false;
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  }, [item.id]);
  return <button type="button" className="hg-thumbnail" aria-label={`预览 ${item.name}`} onClick={() => onPreview(item)}>
    {url ? <img src={url} alt="" /> : url === null ? '预览' : '加载中…'}
  </button>;
}

function Results() {
  const [rows, setRows] = useState([]);
  const [status, setStatus] = useState('');
  const [busy, setBusy] = useState(false);
  const [preview, setPreview] = useState(null);
  const dialog = useRef(null);
  const revision = useRef(0);

  useEffect(() => {
    async function refresh() {
      const current = ++revision.current;
      try {
        const list = await (await request('list')).json();
        if (current === revision.current) setRows(list.sort((a, b) => b.created - a.created));
      } catch (error) {
        setStatus(error.message);
      }
    }
    function generated(event) {
      revision.current++;
      setRows(previous => [event.detail, ...previous]);
      setStatus('');
    }
    container.addEventListener('refresh', refresh);
    container.addEventListener('generated', generated);
    window.addEventListener('hg-session-ready', refresh);
    if (window.hgSessionReady) refresh();
    return () => {
      container.removeEventListener('refresh', refresh);
      container.removeEventListener('generated', generated);
      window.removeEventListener('hg-session-ready', refresh);
    };
  }, []);

  useEffect(() => {
    if (!preview) return;
    dialog.current.showModal();
    return () => {
      if (preview.url.startsWith('blob:')) URL.revokeObjectURL(preview.url);
    };
  }, [preview]);

  async function act(type, item) {
    if (busy) return;
    if (type === 'clear' && !confirm(`清理 ${item.name} 的缓存？成品和缩略图将被删除。`)) return;
    setBusy(true);
    setStatus(type === 'save' ? '正在保存到桌面…' : type === 'preview' ? '正在加载预览…' : '正在清理缓存…');
    try {
      const stream = type === 'preview' && item.name.endsWith('.mp4');
      const response = await request(stream ? 'stream' : type, item.id);
      if (type === 'preview') {
        const url = stream ? `/api/media?video=${item.id}` : URL.createObjectURL(await response.blob());
        setPreview({ name: item.name, url });
        setStatus('');
      } else if (type === 'save') {
        setStatus(`已保存到桌面 · ${await response.text()}`);
      } else {
        revision.current++;
        setRows(previous => previous.filter(row => row.id !== item.id));
        setStatus('已清理缓存。');
      }
    } catch (error) {
      setStatus(error.message);
    } finally {
      setBusy(false);
    }
  }

  const columns = [
    { title: '缩略图', key: 'thumbnail', width: 120, render: (_, item) => <Thumbnail item={item} onPreview={row => act('preview', row)} /> },
    { title: '文件名', dataIndex: 'name', align: 'left', minWidth: 140, render: (name, item) => (
      <div>{name}{item.resolution && <div><small>{item.resolution.replace('x', ' × ')}</small></div>}</div>
    ) },
    { title: '大小', dataIndex: 'size', width: 110, render: sizeLabel },
    { title: '生成时间', dataIndex: 'created', width: 166, render: value => time.format(value * 1000) },
    { title: '操作', key: 'actions', width: 238, render: (_, item) => (
      <div className="hg-result-actions">
        <button type="button" disabled={busy} onClick={() => act('save', item)}>下载{formats[item.name.split('.').pop()]}</button>
        <button type="button" disabled={busy} className="hg-secondary" onClick={() => act('clear', item)}>清理缓存</button>
      </div>
    ) },
  ];
  return <>
    {rows.length > 0 && <>
      <h2>处理结果 <small>{rows.length} 个文件 · {sizeLabel(rows.reduce((sum, row) => sum + row.size, 0))}</small></h2>
      <div className={styles.resultsTable}>
        <HGTable columns={columns} dataSource={rows} rowKey="id" fillHeight={false} mobileMode="card" />
      </div>
    </>}
    <p role="status" className="hg-result-status">{status}</p>
    <dialog ref={dialog} onClose={() => setPreview(null)} aria-label="文件预览">
      {preview && <>
        <div className="hg-toolbar"><strong>{preview.name}</strong><button type="button" onClick={() => dialog.current.close()}>关闭</button></div>
        {preview.name.endsWith('.mp4') ? <video controls autoPlay src={preview.url} /> :
          preview.name.endsWith('.pdf') ? <iframe title="PDF 预览" src={preview.url} /> :
          <img src={preview.url} alt="拼接图片预览" />}
      </>}
    </dialog>
  </>;
}

createRoot(container).render(<Results />);
