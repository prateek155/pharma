/**
 * ISO-8601 week helpers for tracking weekly medicine update compliance
 * and monthly audit matrices.
 */
function getISOWeekInfo(dateInput = new Date()) {
  const d = new Date(Date.UTC(dateInput.getUTCFullYear(), dateInput.getUTCMonth(), dateInput.getUTCDate()));
  const dayNum = d.getUTCDay() || 7; // Mon=1 .. Sun=7
  d.setUTCDate(d.getUTCDate() + 4 - dayNum);
  const isoYear = d.getUTCFullYear();
  const yearStart = new Date(Date.UTC(isoYear, 0, 1));
  const isoWeek = Math.ceil((((d - yearStart) / 86400000) + 1) / 7);

  // Monday and Sunday of that ISO week
  const weekStart = new Date(Date.UTC(dateInput.getUTCFullYear(), dateInput.getUTCMonth(), dateInput.getUTCDate()));
  const currentDayNum = weekStart.getUTCDay() || 7;
  weekStart.setUTCDate(weekStart.getUTCDate() - (currentDayNum - 1));
  const weekEnd = new Date(weekStart);
  weekEnd.setUTCDate(weekStart.getUTCDate() + 6);

  return {
    isoYear,
    isoWeek,
    weekStart: weekStart.toISOString().slice(0, 10),
    weekEnd: weekEnd.toISOString().slice(0, 10),
    label: `W${String(isoWeek).padStart(2, '0')} (${weekStart.toISOString().slice(5, 10)} – ${weekEnd.toISOString().slice(5, 10)})`,
  };
}

/**
 * Returns all ISO weeks overlapping a given YYYY-MM month.
 */
function getWeeksInMonth(yearMonth) {
  const [yearStr, monthStr] = String(yearMonth || '').split('-');
  const now = new Date();
  const year = Number(yearStr) || now.getUTCFullYear();
  const month = Number(monthStr) || (now.getUTCMonth() + 1);

  const firstDay = new Date(Date.UTC(year, month - 1, 1));
  const lastDay = new Date(Date.UTC(year, month, 0));
  const seen = new Map();

  for (let d = new Date(firstDay); d <= lastDay; d.setUTCDate(d.getUTCDate() + 1)) {
    const info = getISOWeekInfo(d);
    const key = `${info.isoYear}-W${String(info.isoWeek).padStart(2, '0')}`;
    if (!seen.has(key)) {
      seen.set(key, { key, ...info });
    }
  }

  return Array.from(seen.values());
}

module.exports = { getISOWeekInfo, getWeeksInMonth };
