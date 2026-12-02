export function hasMobileNumber(text: string): boolean {
  const normalized = text.replace(/[０-９]/g, (digit: string): string =>
    String.fromCharCode(digit.charCodeAt(0) - 0xFEE0))
    .replace(/＋/g, '+')
    .replace(/[‐‑‒–—−－]/g, '-')
    .replace(/[\u00A0\u2000-\u200A\u202F\u3000]/g, ' ');

  // Recognize adjacent but separately printed numbers without extracting a substring from a continuous ID.
  const formatted = /(?:^|[^0-9A-Za-z+])(?:\+?86[ \t-]*)?(?:1[3-9][0-9]{9}|1[3-9][0-9][ \t-]+[0-9]{4}[ \t-]+[0-9]{4})(?=$|[^0-9A-Za-z])/;
  if (formatted.test(normalized)) {
    return true;
  }

  // Some OCR results insert spaces between individual digits. Require the entire numeric run to match.
  const runs = normalized.match(/(?:^|[^0-9A-Za-z+])\+?[0-9](?:[ \t-]*[0-9])*(?=$|[^0-9A-Za-z])/g);
  return runs !== null && runs.some((run: string): boolean => {
    const digits = run.replace(/[^0-9]/g, '');
    return /^(?:86)?1[3-9][0-9]{9}$/.test(digits);
  });
}
