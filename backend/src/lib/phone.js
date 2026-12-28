function normalizePhone(raw) {
  const cleaned = String(raw || '').trim().replace(/[\s\-().]/g, '');
  if (!cleaned) return '';
  if (/^\+66\d{8,9}$/.test(cleaned)) {
    return `0${cleaned.slice(3)}`;
  }
  if (/^66\d{8,9}$/.test(cleaned)) {
    return `0${cleaned.slice(2)}`;
  }
  return cleaned;
}

function isValidPhone(phone) {
  if (!phone) return false;
  return /^(0\d{8,9}|\+[1-9]\d{7,14})$/.test(phone);
}

module.exports = { normalizePhone, isValidPhone };
