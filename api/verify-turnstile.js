// Serverless function to verify Cloudflare Turnstile token
export default async function handler(req, res) {
  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method Not Allowed' });
  }

  try {
    let body = req.body;
    if (typeof body === 'string') {
      try {
        body = JSON.parse(body);
      } catch (e) {
        body = {};
      }
    }
    const token = body?.token;
    if (!token) {
      return res.status(400).json({ success: false, error: 'Turnstile token missing' });
    }

    // Use environment secret key if set, or production Cloudflare Turnstile Secret Key
    const secretKey = process.env.CLOUDFLARE_SECRET_KEY;
    if (!secretKey) {
      return res.status(500).json({ success: false, error: 'CLOUDFLARE_SECRET_KEY belum diatur di Vercel' });
    }

    const formData = new URLSearchParams();
    formData.append('secret', secretKey);
    formData.append('response', token);
    const ip = req.headers['x-forwarded-for'] || req.headers['x-real-ip'];
    if (ip) {
      formData.append('remoteip', String(ip).split(',')[0].trim());
    }

    const cfRes = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
      method: 'POST',
      body: formData,
      headers: {
        'content-type': 'application/x-www-form-urlencoded',
      },
    });

    const outcome = await cfRes.json();
    if (outcome.success) {
      return res.status(200).json({ success: true, message: 'Cloudflare Turnstile verified' });
    } else {
      console.warn('[Cloudflare Turnstile] Verification failed:', outcome);
      return res.status(403).json({ success: false, error: 'Verifikasi keamanan bot gagal', details: outcome['error-codes'] });
    }
  } catch (err) {
    console.error('[Cloudflare Turnstile] Server error:', err);
    return res.status(500).json({ success: false, error: 'Internal verification error', message: err.message });
  }
}
