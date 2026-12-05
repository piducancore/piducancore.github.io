import { mkdir, writeFile, cp, rm } from 'node:fs/promises';
import { home, downloads, notFound, blog, postPage, feed } from '../src/render.mjs';
import { loadPosts } from '../src/posts.mjs';
export async function build() {
  const posts = await loadPosts();
  const out = new URL('../dist/', import.meta.url);
  await rm(out, { recursive: true, force: true });
  await mkdir(new URL('downloads/', out), { recursive: true });
  await cp(new URL('../public/', import.meta.url), out, { recursive: true });
  await mkdir(new URL('assets/vendor/', out), { recursive: true });
  await cp(new URL('../node_modules/tone/build/Tone.js', import.meta.url), new URL('assets/vendor/tone.js', out));
  await cp(new URL('../node_modules/tone/build/Tone.js.LICENSE.txt', import.meta.url), new URL('assets/vendor/Tone.js.LICENSE.txt', out));
  await cp(new URL('../node_modules/tone/LICENSE.md', import.meta.url), new URL('assets/vendor/TONE-LICENSE.md', out));
  await mkdir(new URL('posts/', out), { recursive: true });
  for (const post of posts) {
    const destination = new URL(`posts/${post.slug}/`, out);
    await mkdir(destination, { recursive: true });
    try {
      await cp(new URL(`../posts/${post.slug}/article-assets/`, import.meta.url), new URL('article-assets/', destination), { recursive: true, dereference: false, filter: source => !source.split('/').some(part => part.startsWith('.')) });
    } catch (error) { if (error.code !== 'ENOENT') throw error; }
    await writeFile(new URL('index.html', destination), postPage(post));
  }
  await Promise.all([
    writeFile(new URL('posts/index.html', out), blog(posts)),
    writeFile(new URL('posts/feed.xml', out), feed(posts)),
    writeFile(new URL('index.html', out), home(posts)),
    writeFile(new URL('downloads/index.html', out), downloads()),
    writeFile(new URL('404.html', out), notFound()),
    writeFile(new URL('CNAME', out), 'piducan.dev\n'),
    writeFile(new URL('.nojekyll', out), ''),
    writeFile(new URL('robots.txt', out), 'User-agent: *\nAllow: /\nSitemap: https://piducan.dev/sitemap.xml\n'),
    writeFile(new URL('sitemap.xml', out), '<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>https://piducan.dev/</loc></url><url><loc>https://piducan.dev/downloads/</loc></url><url><loc>https://piducan.dev/posts/</loc></url>' + posts.map(p => `<url><loc>https://piducan.dev${p.path}</loc></url>`).join('') + '</urlset>')
  ]);
  console.log('Built homepage, blog, downloads, and 404 into dist/.');
}
if (process.argv[1] && new URL(`file://${process.argv[1]}`).href === import.meta.url) await build();
