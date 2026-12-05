import { readdir, readFile } from 'node:fs/promises';
import MarkdownIt from 'markdown-it';
import { parse } from 'yaml';
import { codeToHtml, bundledLanguages } from 'shiki';

const markdown = new MarkdownIt({ html: false });
const plainFence = markdown.renderer.rules.fence;
markdown.renderer.rules.fence = (tokens, index, options, env, renderer) =>
  tokens[index].meta?.highlighted ?? plainFence(tokens, index, options, env, renderer);

export async function parsePost(source, slug) {
  const fail = message => { throw new Error(`posts/${slug}/page.md: ${message}`); };
  if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(slug)) fail('use a lowercase, hyphen-separated folder name');
  const match = source.replace(/\r\n/g, '\n').match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/);
  if (!match) fail('add YAML frontmatter with date and description');
  const meta = parse(match[1]);
  if (!meta || typeof meta !== 'object') fail('invalid metadata');
  if (meta.draft !== undefined && typeof meta.draft !== 'boolean') fail('draft must be true or false');
  if (meta.draft === true) return null;
  if (typeof meta.date !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(meta.date) || !Number.isFinite(Date.parse(meta.date)) || new Date(meta.date).toISOString().slice(0,10) !== meta.date) fail('date must be a valid YYYY-MM-DD');
  if (typeof meta.description !== 'string' || !meta.description.trim()) fail('description is required');
  const tokens = markdown.parse(match[2], {});
  if (tokens[0]?.type !== 'heading_open' || tokens[0].tag !== 'h1' || tokens.filter(t => t.type === 'heading_open' && t.tag === 'h1').length !== 1) fail('start with exactly one # title');
  const title = tokens[1].children.map(t => t.content).join('');
  const body = tokens.slice(3);
  await Promise.all(body.filter(token => token.type === 'fence').map(async token => {
    const lang = token.info.trim().split(/\s+/)[0].toLowerCase();
    // Unlabelled, plain-text, and unknown fences retain Markdown-it's escaped output.
    if (!Object.hasOwn(bundledLanguages, lang)) return;
    token.meta = { highlighted: await codeToHtml(token.content.replace(/\n$/, ''), {
      lang,
      themes: { light: 'github-light', dark: 'github-dark' },
      defaultColor: false,
    }) };
  }));
  const headings = [];
  const used = new Set();
  for (let i = 0; i < body.length; i++) {
    if (body[i].type !== 'heading_open') continue;
    const text = body[i+1].children.map(t => t.content).join('');
    const base = text.toLowerCase().normalize('NFKD').replace(/[^\p{L}\p{N}]+/gu,'-').replace(/^-|-$/g,'') || 'section';
    let id = base, suffix = 2;
    while (used.has(id)) id = `${base}-${suffix++}`;
    used.add(id); body[i].attrSet('id', id);
    if (body[i].tag === 'h2') headings.push({ id, text });
  }
  let html = markdown.renderer.render(body, markdown.options, {});
  html = html.replaceAll('<table>', '<div class="table-scroll" role="region" aria-label="Article table" tabindex="0"><table>').replaceAll('</table>', '</table></div>');
  return { slug, title, date: meta.date, description: meta.description.trim(), path: `/posts/${slug}/`, html, headings };
}
export async function loadPosts(root = new URL('../posts/', import.meta.url)) {
  let entries;
  try { entries = await readdir(root, { withFileTypes: true }); } catch (error) { if (error.code === 'ENOENT') return []; throw error; }
  const posts = [];
  for (const entry of entries.filter(e => e.isDirectory() && !e.name.startsWith('.'))) {
    const post = await parsePost(await readFile(new URL(`${entry.name}/page.md`, root), 'utf8'), entry.name);
    if (post) posts.push(post);
  }
  return posts.sort((a,b) => b.date.localeCompare(a.date) || a.slug.localeCompare(b.slug));
}
