import test from 'node:test';
import assert from 'node:assert/strict';
import {
  buatNineRouterClient,
  buatGeminiDirectClient,
  buatAiClientDariEnv,
} from './nineRouterClient.js';

test('buatAiClientDariEnv memilih Gemini Direct jika hanya GEMINI_API_KEY diset dan 9Router bila 9Router lengkap', async () => {
  assert.equal(buatAiClientDariEnv({}), null);

  let calledUrl = '';
  let calledHeaders = {};
  let sentBody = null;
  const fakeFetch = async (url, init) => {
    calledUrl = String(url);
    calledHeaders = init.headers || {};
    sentBody = JSON.parse(init.body);
    return new Response(JSON.stringify({
      candidates: [{
        content: {
          parts: [{ text: 'Strategi konten IG: sorot ketebalan PP 7g & sablon 2 warna anti luntur.' }],
        },
      }],
    }), { status: 200 });
  };

  const geminiClient = buatAiClientDariEnv(
    { GEMINI_API_KEY: 'gm-test-key' },
    { fetchImpl: fakeFetch },
  );
  assert.ok(geminiClient);
  const reply = await geminiClient.tanyaAiBebas({
    text: 'Bikin ide konten IG untuk cup 16oz bulan ini',
    role: 'owner',
    namaStaf: 'Juliano',
    ringkasanErp: { totalSku: 74, omzetBulanIni: 85000000 },
  });
  assert.match(calledUrl, /generativelanguage\.googleapis\.com\/v1beta\/models\/gemini-3\.5-flash-lite:generateContent$/);
  assert.equal(calledHeaders['x-goog-api-key'], 'gm-test-key');
  assert.doesNotMatch(calledUrl, /gm-test-key/);
  assert.match(sentBody.systemInstruction.parts[0].text, /74/);
  assert.match(reply, /Strategi konten IG/);

  // Test generateGambarProduk di Gemini Direct
  const imgFetch = async (url, init) => {
    assert.match(String(url), /models\/gemini-3\.1-flash-image:generateContent$/);
    assert.equal(init.headers['x-goog-api-key'], 'gm-test-key');
    return new Response(JSON.stringify({
      candidates: [{
        content: {
          parts: [
            { text: 'Mockup cup 16oz studio' },
            { inlineData: { mimeType: 'image/png', data: 'iVBORw0KGgoAAAANS' } },
          ],
        },
      }],
    }), { status: 200 });
  };
  const imgClient = buatGeminiDirectClient({ apiKey: 'gm-test-key', fetchImpl: imgFetch });
  const imgRes = await imgClient.generateGambarProduk({ prompt: 'Foto studio cup sablon 16oz kafe aesthetic' });
  assert.equal(imgRes.mimeType, 'image/png');
  assert.equal(imgRes.imageBase64, 'iVBORw0KGgoAAAANS');
  assert.equal(imgRes.caption, 'Mockup cup 16oz studio');

  // Test function call routing di Gemini Direct
  const fnFetch = async () => new Response(JSON.stringify({
    candidates: [{
      content: {
        parts: [{ functionCall: { name: 'buat_draft_invoice', args: { customer: 'Kopi Ruang Rasa', qty: 10000, hargaSatuan: 380 } } }],
      },
    }],
  }), { status: 200 });
  const geminiToolClient = buatGeminiDirectClient({ apiKey: 'gm-test-key', fetchImpl: fnFetch });
  const routed = await geminiToolClient({ text: 'Buatin penawaran Kopi Ruang Rasa 10rb cup @380', role: 'owner' });
  assert.equal(routed.tool, 'buat_draft_invoice');
  assert.equal(routed.params.customer, 'Kopi Ruang Rasa');
  assert.equal(routed.params.qty, 10000);

  // Test vision inlineData di Gemini Direct
  const visionFetch = async (_u, init) => {
    const parsed = JSON.parse(init.body);
    assert.ok(parsed.contents[0].parts[1].inlineData.data);
    return new Response(JSON.stringify({
      candidates: [{
        content: {
          parts: [{ text: '{"jenis":"PENGELUARAN","nominal":45000,"kategori":"Bensin","keterangan":"Pertalite","rekening":"1101 Kas Tunai"}' }],
        },
      }],
    }), { status: 200 });
  };
  const geminiVision = buatGeminiDirectClient({ apiKey: 'gm-test-key', fetchImpl: visionFetch });
  const vRes = await geminiVision.analisisGambar({ imageBuffer: Buffer.from('img-bytes'), mimeType: 'image/jpeg' });
  assert.equal(vRes.nominal, 45000);
  assert.equal(vRes.jenis, 'PENGELUARAN');

  // Test 9Router tanyaAiBebas
  const nrFetch = async (url, init) => {
    assert.match(String(url), /\/chat\/completions$/);
    const body = JSON.parse(init.body);
    assert.equal(body.messages.length, 2);
    return new Response(JSON.stringify({
      choices: [{ message: { content: 'Saran bundling cup + tutup mengurangi ketimpangan stok.' } }],
    }), { status: 200 });
  };
  const nrClient = buatNineRouterClient({ url: 'https://router.example/v1', apiKey: 'nr-key', fetchImpl: nrFetch });
  const nrReply = await nrClient.tanyaAiBebas({ text: 'Cara atasi defisit tutup?', ringkasanErp: { totalSku: 74 } });
  assert.match(nrReply, /bundling cup/);
});

test('9Router mendukung multi-model auto-fallback saat HTTP 429, runtime setModel(), dan generateGambarProduk', async () => {
  const seenModels = [];
  const fallbackFetch = async (_url, init) => {
    const body = JSON.parse(init.body);
    seenModels.push(body.model);
    if (body.model === 'gemini/gemini-2.5-flash') {
      return new Response(JSON.stringify({ error: { message: 'Rate limited' } }), { status: 429 });
    }
    return new Response(JSON.stringify({
      choices: [{ message: { content: `Dijawab oleh ${body.model}` } }],
    }), { status: 200 });
  };

  const client = buatAiClientDariEnv(
    {
      NINE_ROUTER_URL: 'https://router.example/v1',
      NINE_ROUTER_API_KEY: 'nr-key',
      NINE_ROUTER_MODEL: 'gemini/gemini-2.5-flash',
      NINE_ROUTER_MODELS: 'gemini/gemini-2.5-flash,openai/gpt-4o-mini,anthropic/claude-3-5-haiku',
    },
    { fetchImpl: fallbackFetch },
  );

  assert.equal(client.provider, '9router');
  assert.equal(client.getActiveModel(), 'gemini/gemini-2.5-flash');
  const ans = await client.tanyaAiBebas({ text: 'Strategi promo Q4?' });
  assert.deepEqual(seenModels, ['gemini/gemini-2.5-flash', 'openai/gpt-4o-mini']);
  assert.equal(ans, 'Dijawab oleh openai/gpt-4o-mini');
  assert.equal(client.getActiveModel(), 'openai/gpt-4o-mini');

  const sw = client.setModel('anthropic/claude-3-5-haiku');
  assert.equal(sw.activeModel, 'anthropic/claude-3-5-haiku');
  assert.equal(client.getActiveModel(), 'anthropic/claude-3-5-haiku');
  const ans2 = await client.tanyaAiBebas({ text: 'Cek pesan kedua' });
  assert.equal(ans2, 'Dijawab oleh anthropic/claude-3-5-haiku');

  // Test 9Router generateGambarProduk dengan fallback 429 antar model gambar
  const imgSeen = [];
  const imgNrFetch = async (url, init) => {
    assert.match(String(url), /\/images\/generations$/);
    const body = JSON.parse(init.body);
    imgSeen.push(body.model);
    if (body.model === 'openai/gpt-image-1') {
      return new Response('quota exceeded', { status: 429 });
    }
    return new Response(JSON.stringify({
      data: [{ b64_json: 'PNG_BASE64_FROM_9ROUTER', revised_prompt: 'Cup 16oz studio' }],
    }), { status: 200 });
  };

  const imgNrClient = buatAiClientDariEnv(
    {
      NINE_ROUTER_URL: 'https://router.example/v1',
      NINE_ROUTER_API_KEY: 'nr-key',
      NINE_ROUTER_IMAGE_MODELS: 'openai/gpt-image-1,gemini/gemini-2.5-flash-image',
    },
    { fetchImpl: imgNrFetch },
  );
  const imgRes = await imgNrClient.generateGambarProduk({ prompt: 'Foto studio cup sablon 16oz' });
  assert.deepEqual(imgSeen, ['openai/gpt-image-1', 'gemini/gemini-2.5-flash-image']);
  assert.equal(imgRes.imageBase64, 'PNG_BASE64_FROM_9ROUTER');
  assert.equal(imgRes.provider, '9router');
  assert.equal(imgRes.model, 'gemini/gemini-2.5-flash-image');
});

test('9Router ECONNREFUSED fast-fail dalam 1 percobaan & otomatis fallback ke Gemini untuk chat dan routing', async () => {
  let nineRouterAttempts = 0;
  let geminiCalls = 0;
  const dualFetch = async (url, init) => {
    const u = String(url);
    if (u.startsWith('http://127.0.0.1:20128/')) {
      nineRouterAttempts += 1;
      const err = new Error('fetch failed: connect ECONNREFUSED 127.0.0.1:20128');
      err.cause = { code: 'ECONNREFUSED' };
      throw err;
    }
    geminiCalls += 1;
    const parsed = JSON.parse(init.body);
    if (parsed.tools) {
      return new Response(JSON.stringify({
        candidates: [{
          content: {
            parts: [{ functionCall: { name: 'stok', args: { query: '16 oz' } } }],
          },
        }],
      }), { status: 200 });
    }
    return new Response(JSON.stringify({
      candidates: [{
        content: {
          parts: [{ text: 'Balasan fallback Gemini saat tunnel 9Router offline.' }],
        },
      }],
    }), { status: 200 });
  };

  const client = buatAiClientDariEnv(
    {
      NINE_ROUTER_URL: 'http://127.0.0.1:20128/v1',
      NINE_ROUTER_API_KEY: 'nr-test-key',
      NINE_ROUTER_MODELS: 'gc/gemini-3-flash-preview,gc/gemini-2.5-flash,ds/deepseek-chat,kc/google/gemini-2.5-flash',
      GEMINI_API_KEY: 'gm-fallback-key',
    },
    { fetchImpl: dualFetch },
  );

  // 1) Tool routing: harus stop di percobaan ke-1 ECONNREFUSED (tidak mencoba 4 model 9Router) dan fallback ke Gemini
  const routed = await client({ text: 'Cek stok cup 16 oz', role: 'admin' });
  assert.equal(nineRouterAttempts, 1);
  assert.equal(geminiCalls, 1);
  assert.equal(routed.tool, 'stok');
  assert.equal(routed.params.query, '16 oz');

  // 2) Chat bebas: tetap 1 attempt per request ke 9Router lalu otomatis fallback ke Gemini
  const freeReply = await client.tanyaAiBebas({ text: 'Saran stok awal bulan?', role: 'owner' });
  assert.equal(nineRouterAttempts, 2);
  assert.equal(geminiCalls, 2);
  assert.match(freeReply, /fallback Gemini/);
});
