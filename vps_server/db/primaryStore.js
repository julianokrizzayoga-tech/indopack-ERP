export function assertPrimaryDatabase({
  nodeEnv = process.env.NODE_ENV,
  postgresActive,
}) {
  if (nodeEnv === 'production' && !postgresActive) {
    throw new Error('PostgreSQL wajib aktif di production; SQLite fallback ditolak.');
  }
  return postgresActive ? 'postgresql' : 'sqlite';
}
