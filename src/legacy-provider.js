// Reserved identifiers from older configurations; these providers are no longer supplied by the service.
export const CLOUD_PROVIDER = 'openskydive-cloud';
export const LIVE_PROVIDER = `${CLOUD_PROVIDER}-live`;
export const isCloud = (name) => name === CLOUD_PROVIDER || String(name ?? '').startsWith(`${CLOUD_PROVIDER}-`);
