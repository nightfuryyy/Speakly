// Never read the app's runtime credential or an implicit .env. Do not forward a
// DSN (especially query options) to the driver. A separate, short-lived account
// needs only SELECT + INSERT on this one catalog; --verify needs SELECT only.
export function connectionOptions(raw, database) {
  const invalid = new Error('Expected a matching, non-root TiDB Cloud seed URL without options.')
  if (
    !raw ||
    !/^[A-Za-z0-9_]{1,64}$/.test(database) ||
    /^(mysql|information_schema|metrics_schema|performance_schema|sys|test)$/i.test(database) ||
    /[?#\\\s]/.test(raw)
  )
    throw invalid
  let url, user, password
  try {
    url = new URL(raw)
    user = decodeURIComponent(url.username)
    password = decodeURIComponent(url.password)
  } catch {
    throw invalid
  }
  if (
    url.protocol !== 'mysql:' ||
    !/^(?:[a-z0-9-]+\.)+tidbcloud\.com$/i.test(url.hostname) ||
    (url.port && url.port !== '4000') ||
    url.pathname !== '/' + database ||
    !/^[a-z0-9_-]+(?:\.[a-z0-9_-]+)*$/i.test(user) ||
    /(^|\.)root$/i.test(user) ||
    !password ||
    password.includes('\0')
  )
    throw invalid

  return {
    host: url.hostname,
    port: 4000,
    user,
    password,
    database,
    ssl: { rejectUnauthorized: true, verifyIdentity: true, minVersion: 'TLSv1.2' },
    charset: 'UTF8MB4_BIN',
    multipleStatements: false,
    connectTimeout: 10000,
  }
}
