const publicProductionOrigin = 'https://cric-goat.vercel.app'

/** Use the public production alias for auth callbacks and invites from Vercel deployments. */
export function getAppUrl(path = ''): string {
  const origin = import.meta.env.PROD ? publicProductionOrigin : window.location.origin
  return new URL(path, `${origin}/`).toString()
}
