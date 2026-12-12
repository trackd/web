// Explicit ?verify browser acceptance mode. Ordinary docs do not load this file.
window.addEventListener('error',event=>{document.documentElement.dataset.lastError=event.message+' '+event.filename+':'+event.lineno+' '+event.error?.stack;});
export async function verify(player,root,kind) {
  const report=document.createElement('pre');report.id='browser-verification';report.className='browser-verification';document.querySelector('main').prepend(report);
  const painted=()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
  try {
    await player.seek(.001);
    const source=root.dataset.cast??root.dataset.bundle;
    const metadataUrl=source.replace(/\.cast$|\.rewind\.zst$/,'.json');
    const meta=await(await fetch(metadataUrl)).json();
    const checks=(JSON.parse(root.dataset.verification??'{}')??{});
    if(meta.presentation) {
      await player.seek(.001);await painted();
      if(!root.querySelector('.ap-term-text')?.textContent.trim())throw Error('Empty opening frame');
      await player.seek('100%');await painted();
      const ending=root.querySelector('.ap-term-text')?.textContent??'';
      if(!ending.trim())throw Error('Empty ending frame');
      for(const value of checks.endingIncludes??[])if(!ending.includes(value))throw Error('Expected ending content missing: '+value);
    }
    await player.seek(player.getDuration()*.55);await painted();
    const terminal=root.querySelector('.ap-term-text');
    if(!terminal?.textContent.trim())throw Error('Empty midpoint terminal');
    if(kind==='official'&&!document.querySelector('[data-rewind-addon]')&&performance.getEntriesByType('resource').some(resource=>resource.name.includes('/addon/')))throw Error('Plain page loaded addon resources');
    const images=[...root.querySelectorAll('.rewind-image-layer img')];
    await Promise.all(images.map(image=>image.decode()));
    if(kind==='addon'&&!checks.allowNoMidpointImages&&!images.length)throw Error('Graphics recording has no visible midpoint images');
    if(kind==='addon'&&checks.imagesAtFraction) {
      await player.seek(player.getDuration()*checks.imagesAtFraction.fraction);await painted();
      const dashboard=[...root.querySelectorAll('.rewind-image-layer img')];
      await Promise.all(dashboard.map(image=>image.decode()));
      if(dashboard.length!==checks.imagesAtFraction.count)throw Error('Unexpected image count at configured position');
    }
    if(kind==='addon'&&checks.imageTimes) {
      await player.seek(checks.imageTimes[0]);await painted();
      const first=[...root.querySelectorAll('.rewind-image-layer img')].map(image=>image.src).join('|');
      await player.seek(checks.imageTimes[1]);await painted();
      const later=[...root.querySelectorAll('.rewind-image-layer img')];
      await Promise.all(later.map(image=>image.decode()));
      if(!first||!later.length)throw Error('SIXEL chart image missing');
      if(checks.changingImages&&first===later.map(image=>image.src).join('|'))throw Error('Recorded image did not change');
      if(checks.activeImageCount!==undefined&&later.length!==checks.activeImageCount)throw Error('Unexpected active image placement count');
    }
    if(kind==='addon'&&checks.protocolsAtTimes) {
      for(const check of checks.protocolsAtTimes) {
        await player.seek(check.seconds);await painted();
        const placed=[...root.querySelectorAll('.rewind-image-layer img')];
        await Promise.all(placed.map(image=>image.decode()));
        if(!placed.some(image=>image.closest('[data-protocol]')?.dataset.protocol===check.protocol))throw Error('Missing '+check.protocol+' image at '+check.seconds+' seconds');
      }
    }
    await player.seek('100%');await painted();
    if(meta.exitCode!==0)throw Error('Recording did not exit successfully');
    if(/EXAMPLE_COMPLETE|HELP_3_COMPLETE|HELP_MOUSE_COMPLETE|DESIGNER_MOUSE_COMPLETE/.test(terminal.textContent))throw Error('Internal readiness label visible');
    await player.seek(player.getDuration()*.55);await painted();
    report.textContent=JSON.stringify({name:'BrowserRecording_'+meta.cast.replace(/\.cast$/,''),passed:true,kind,images:images.length,addonRequests:performance.getEntriesByType('resource').filter(resource=>resource.name.includes('/addon/')).map(resource=>resource.name)},null,2);
    report.dataset.passed='true';
  }catch(error){report.textContent='FAIL '+error.message;report.dataset.passed='false';}
  const reports=[...document.querySelectorAll('.browser-verification')];
  if(reports.length===document.querySelectorAll('[data-official-player],[data-rewind-addon]').length&&reports.every(node=>node.dataset.passed==='true'))document.body.dataset.verified='true';
}
