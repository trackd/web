// Own Blob URLs by source image, independently of placement count. Pixel budgets
// describe URL ownership/decode candidates, not a hard browser memory limit.
export function createImageResources(assets, entries, {cachePixels = 16777216, framePixels = 33554432} = {}) {
  if (!Number.isSafeInteger(cachePixels) || cachePixels < 0 || cachePixels > 33554432 ||
      !Number.isSafeInteger(framePixels) || framePixels < 1 || framePixels > 33554432)
    throw new Error('Invalid image pixel budget.');
  const resources = new Map(), byAsset = new Map(), cached = new Map(), assetUrls = new Set();
  let disposed = false, activePixels = 0, createdUrls = 0, revokedUrls = 0, encodedBytes = 0;
  for (const [id, asset] of Object.entries(assets)) {
    let resource = resources.get(asset.url);
    if (!resource) {
      const bytes = entries.get(asset.url);
      resource = {bytes, pixels:asset.width * asset.height, active:false, url:null};
      resources.set(asset.url, resource);
      encodedBytes += bytes.byteLength;
    }
    byAsset.set(id, resource);
  }
  function revoke(resource) {
    URL.revokeObjectURL(resource.url);
    assetUrls.delete(resource.url);
    resource.url = null;
    cached.delete(resource);
    revokedUrls++;
  }
  return {
    assetUrls,
    has(id) { return !disposed && byAsset.has(id); },
    selectFrame(images) {
      if (disposed) return;
      for (const resource of resources.values()) resource.active = false;
      activePixels = 0;
      for (const image of images) {
        const resource = byAsset.get(image.asset);
        if (!resource || resource.active || activePixels + resource.pixels > framePixels) continue;
        resource.active = true;
        activePixels += resource.pixels;
      }
    },
    url(id) {
      const resource = byAsset.get(id);
      if (disposed || !resource?.active) return undefined;
      if (!resource.url) {
        resource.url = URL.createObjectURL(new Blob([resource.bytes], {type:'image/png'}));
        assetUrls.add(resource.url);
        createdUrls++;
      }
      cached.delete(resource);
      cached.set(resource, resource);
      return resource.url;
    },
    // Call after old IMG sources have been cleared. Active sources are pinned;
    // only least-recently-used inactive URLs can be revoked.
    trim() {
      let inactive = 0;
      for (const resource of cached.values()) if (!resource.active) inactive += resource.pixels;
      for (const resource of cached.values()) {
        if (inactive <= cachePixels) break;
        if (resource.active) continue;
        inactive -= resource.pixels;
        revoke(resource);
      }
    },
    get stats() {
      let inactivePixels = 0;
      for (const resource of cached.values()) if (!resource.active) inactivePixels += resource.pixels;
      return Object.freeze({cachePixels,framePixels,activePixels,inactivePixels,
        residentUrls:cached.size,createdUrls,revokedUrls,encodedBytes,disposed});
    },
    dispose() {
      if (disposed) return;
      disposed = true;
      for (const resource of cached.values()) revoke(resource);
      resources.clear(); byAsset.clear(); assetUrls.clear();
      activePixels = encodedBytes = 0;
    }
  };
}
