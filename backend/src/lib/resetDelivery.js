async function postWebhook(url, payload, headers = {}) {
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: JSON.stringify(payload),
  });
  if (!response.ok) {
    throw new Error(`Delivery webhook failed with status ${response.status}`);
  }
}

function parseSender(rawFrom) {
  const fallbackEmail = 'patongwatanyoo@gmail.com';
  if (!rawFrom) {
    return { name: 'DeptClaim', email: fallbackEmail };
  }
  const match = rawFrom.match(/^(.*)<([^>]+)>$/);
  if (match) {
    return {
      name: match[1].trim() || 'DeptClaim',
      email: match[2].trim(),
    };
  }
  return { name: 'DeptClaim', email: rawFrom.trim() };
}

async function sendViaBrevo({ to, subject, text, html }) {
  const apiKey = process.env.BREVO_API_KEY;
  const sender = parseSender(process.env.EMAIL_FROM);

  const response = await fetch('https://api.brevo.com/v3/smtp/email', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'api-key': apiKey,
    },
    body: JSON.stringify({
      sender,
      to: [{ email: to }],
      subject,
      textContent: text,
      htmlContent: html,
    }),
  });

  if (!response.ok) {
    const errorBody = await response.text().catch(() => '');
    throw new Error(`Brevo API failed with status ${response.status}: ${errorBody}`);
  }

  return response.json();
}

async function sendViaResend({ to, subject, text, html }) {
  const apiKey = process.env.RESEND_API_KEY;
  const from = process.env.EMAIL_FROM || 'DeptClaim <onboarding@resend.dev>';

  const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${apiKey}`,
    },
    body: JSON.stringify({
      from,
      to: [to],
      subject,
      text,
      html,
    }),
  });

  if (!response.ok) {
    const errorBody = await response.text().catch(() => '');
    throw new Error(`Resend API failed with status ${response.status}: ${errorBody}`);
  }

  return response.json();
}

async function sendEmailResetCode({ to, code, expiresInMinutes }) {
  const subject = 'รหัสยืนยันสำหรับรีเซ็ตรหัสผ่าน DeptClaim';
  const text = `รหัสยืนยันของคุณคือ ${code} (หมดอายุภายใน ${expiresInMinutes} นาที)`;
  const html = `
    <div style="font-family: sans-serif; line-height: 1.6; color: #1f2937;">
      <h2 style="margin-bottom: 8px;">รีเซ็ตรหัสผ่าน DeptClaim</h2>
      <p>คุณได้ส่งคำขอรีเซ็ตรหัสผ่านสำหรับบัญชีที่ผูกกับอีเมลนี้</p>
      <p style="font-size: 28px; font-weight: bold; letter-spacing: 6px; margin: 20px 0; color: #111827;">
        ${code}
      </p>
      <p>รหัสนี้จะหมดอายุภายใน <strong>${expiresInMinutes} นาที</strong> หากคุณไม่ได้เป็นคนส่งคำขอนี้ สามารถละเว้นอีเมลฉบับนี้ได้ครับ</p>
    </div>
  `;

  if (process.env.BREVO_API_KEY) {
    await sendViaBrevo({ to, subject, text, html });
    return { delivered: true, provider: 'brevo' };
  }

  if (process.env.RESEND_API_KEY) {
    await sendViaResend({ to, subject, text, html });
    return { delivered: true, provider: 'resend' };
  }

  if (process.env.EMAIL_WEBHOOK_URL) {
    const headers = process.env.EMAIL_WEBHOOK_TOKEN
      ? { Authorization: `Bearer ${process.env.EMAIL_WEBHOOK_TOKEN}` }
      : {};
    await postWebhook(process.env.EMAIL_WEBHOOK_URL, { to, subject, text, code, expiresInMinutes }, headers);
    return { delivered: true, provider: 'webhook' };
  }

  if (process.env.NODE_ENV !== 'production') {
    console.info(`[PasswordReset:Email] to=${to} code=${code} expiresInMinutes=${expiresInMinutes}`);
  } else {
    console.info(`[PasswordReset:Email] to=${to} expiresInMinutes=${expiresInMinutes}`);
  }
  return { delivered: true, provider: 'console' };
}

async function sendSmsResetCode({ to, code, expiresInMinutes }) {
  const text = `DeptClaim: รหัสยืนยันรีเซ็ตรหัสผ่านของคุณคือ ${code} (หมดอายุใน ${expiresInMinutes} นาที)`;

  if (process.env.SMS_WEBHOOK_URL) {
    const headers = process.env.SMS_WEBHOOK_TOKEN
      ? { Authorization: `Bearer ${process.env.SMS_WEBHOOK_TOKEN}` }
      : {};
    await postWebhook(process.env.SMS_WEBHOOK_URL, { to, text, code, expiresInMinutes }, headers);
    return { delivered: true, provider: 'webhook' };
  }

  if (process.env.NODE_ENV !== 'production') {
    console.info(`[PasswordReset:SMS] to=${to} code=${code} expiresInMinutes=${expiresInMinutes}`);
  } else {
    console.info(`[PasswordReset:SMS] to=${to} expiresInMinutes=${expiresInMinutes}`);
  }
  return { delivered: true, provider: 'console' };
}

async function sendPasswordResetCode({ channel, target, code, expiresInMinutes }) {
  if (channel === 'sms') {
    return sendSmsResetCode({ to: target, code, expiresInMinutes });
  }
  return sendEmailResetCode({ to: target, code, expiresInMinutes });
}

module.exports = {
  sendEmailResetCode,
  sendSmsResetCode,
  sendPasswordResetCode,
};