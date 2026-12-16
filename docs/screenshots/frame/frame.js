// Frames phone screenshots in appscreen's 3D Samsung Galaxy S25 Ultra model.
// usage: node frame.js <appscreen-dir> <cdn-dir> <out-dir> <in.png>...
// appscreen: https://github.com/yuzu-hub/appscreen (MIT), served on http://localhost:8765.
// <cdn-dir> holds three.min.js, jszip.min.js, GLTFLoader.js, OrbitControls.js (the files appscreen loads from a CDN).
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const [, , , cdn, out, ...files] = process.argv;
const map = {
  'cdnjs.cloudflare.com/ajax/libs/jszip/3.10.1/jszip.min.js': 'jszip.min.js',
  'cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js': 'three.min.js',
  'cdn.jsdelivr.net/npm/three@0.128.0/examples/js/loaders/GLTFLoader.js': 'GLTFLoader.js',
  'cdn.jsdelivr.net/npm/three@0.128.0/examples/js/controls/OrbitControls.js': 'OrbitControls.js',
};
(async () => {
  const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-webgl', '--ignore-gpu-blocklist', '--no-sandbox'] });
  const p = await b.newPage({ viewport: { width: 1600, height: 950 } });
  await p.route(/^https:\/\/(cdnjs|cdn\.jsdelivr)/, (r) => {
    const f = map[r.request().url().replace('https://', '')];
    return f ? r.fulfill({ body: fs.readFileSync(path.join(cdn, f)), contentType: 'application/javascript' }) : r.abort();
  });
  await p.goto('http://localhost:8765/index.html');
  await p.waitForTimeout(1500);
  for (const f of files) {
    await p.setInputFiles('#file-input', f);
    await p.waitForTimeout(1200);
    await p.click('#bg-type-selector button[data-type="solid"]').catch(async () => {
      await p.click('text=Background'); await p.click('#bg-type-selector button[data-type="solid"]');
    });
    await p.fill('#solid-color-hex', '#14150f');
    await p.click('text=Device');
    await p.click('#device-type-selector button[data-type="3d"]');
    await p.click('#device-3d-selector button:has-text("Samsung")');
    await p.waitForTimeout(3500);
    const url = await p.evaluate(() => { updateCanvas(); return document.getElementById('preview-canvas').toDataURL('image/png'); });
    fs.writeFileSync(path.join(out, path.basename(f)), Buffer.from(url.split(',')[1], 'base64'));
    console.log('framed', f);
    await p.evaluate(() => { state.screenshots.splice(0); state.selectedIndex = 0; });
  }
  await b.close();
})();
