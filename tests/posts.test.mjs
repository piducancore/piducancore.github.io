import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { parsePost, loadPosts } from '../src/posts.mjs';
import { postPage, feed } from '../src/render.mjs';
const source = (date = '2026-12-04') => `---\ndate: ${date}\ndescription: A note & an example\n---\n# Hello world\n\n## A section\n\n<script>alert(1)</script>\n\n## A section\n\n[Bad](javascript:alert(1))\n\n| One | Two |\n| --- | --- |\n| A | B |\n`;
test('Markdown produces safe HTML, unique anchors, and accessible tables', async () => {
  const post = await parsePost(source(), 'hello-world');
  assert.deepEqual(post.headings.map(h => h.id), ['a-section','a-section-2']);
  assert.ok(!post.html.includes('<script>'));
  assert.ok(!post.html.includes('href="javascript:'));
  assert.ok(post.html.includes('tabindex="0"'));
  assert.equal((postPage(post).match(/<h1[ >]/g)||[]).length,1);
  assert.ok(feed([post]).includes('A note &amp; an example'));
});
test('metadata errors identify the post; drafts need no publication date', async () => {
  await assert.rejects(() => parsePost(source('2026-02-30'), 'hello-world'), /valid YYYY-MM-DD/);
  await assert.rejects(() => parsePost(source(), '../escape'), /folder name/);
  await assert.rejects(() => parsePost(source().replace('# Hello world', 'No title'), 'hello'), /# title/);
  assert.equal(await parsePost('---\ndraft: true\n---\nUnfinished', 'draft'), null);
});
test('folder discovery sorts newest first and excludes drafts', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'piducan-posts-'));
  try {
    for (const [name, text] of [['older',source('2026-01-01')], ['newer',source()], ['draft','---\ndraft: true\n---\nPrivate']]) {
      await mkdir(join(dir,name)); await writeFile(join(dir,name,'page.md'),text);
    }
    assert.deepEqual((await loadPosts(pathToFileURL(dir+'/'))).map(p => p.slug), ['newer','older']);
  } finally { await rm(dir,{ recursive:true,force:true }); }
});
test('code fences highlight known languages in both themes and safely fall back', async () => {
  const post = await parsePost(source() + '\n```js\nconst value = "<script>";\n```\n\n```unknown-language\n<script>alert(1)</script>\n```\n\n```text\nplain output\n```\n', 'code');
  assert.match(post.html, /class="shiki /);
  assert.match(post.html, /--shiki-light:/);
  assert.match(post.html, /--shiki-dark:/);
  assert.ok(!post.html.includes('<script>'));
  assert.match(post.html, /language-unknown-language/);
  assert.match(post.html, /language-text">plain output/);
  assert.ok(!post.html.includes('<script src='));
});
