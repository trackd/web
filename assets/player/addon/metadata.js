const snapshots=new WeakMap();
export function recordingMetadata(root,signal) {
  if(!root.dataset.metadata)return Promise.resolve(null);
  if(!snapshots.has(root))snapshots.set(root,(async()=>{
    const response=await fetch(root.dataset.metadata,{signal,cache:'no-cache'});
    if(!response.ok)throw new Error('Could not revalidate recording metadata.');
    const metadata=await response.json();
    if(!['official','addon'].includes(metadata.player)||!/^[A-Za-z0-9._-]+\.cast$/.test(metadata.cast)||!/^[a-f0-9]{64}$/.test(metadata.sha256))throw new Error('Invalid recording metadata.');
    if(metadata.bundle&&!/^[A-Za-z0-9._-]+\.rewind(?:\.zst)?$/.test(metadata.bundle))throw new Error('Invalid recording bundle name.');
    return metadata;
  })());
  return snapshots.get(root);
}
export async function verifyRecording(bytes,expected) {
  if(expected===undefined)return;
  if(!/^[a-f0-9]{64}$/.test(expected))throw new Error('Invalid recording hash.');
  const digest=new Uint8Array(await crypto.subtle.digest('SHA-256',bytes));
  const actual=[...digest].map(value=>value.toString(16).padStart(2,'0')).join('');
  if(actual!==expected)throw new Error('Recording and metadata differ. Refreshed files may still be propagating; reload to retry.');
}
