class HGMenu extends HTMLElement {
  connectedCallback() {
    this.innerHTML = `
      <div class="hg-brand"><span>HG</span>工具箱</div>
      <nav aria-label="工具菜单">
        <a href="#file-cleanup">
          <span class="hg-folder" aria-hidden="true"></span>文件清理
        </a>
        <a href="#image-processing">
          <span class="hg-picture" aria-hidden="true"></span>图片处理
        </a>
        <a href="#tool-guide">
          <span class="hg-guide" aria-hidden="true">i</span>工具说明
        </a>
      </nav>
      <div class="hg-local">文件仅在本机处理</div>
    `;
  }
}

customElements.define('hg-menu', HGMenu);
