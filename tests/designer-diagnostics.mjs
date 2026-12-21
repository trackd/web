export function reportDesignerErrors(page,origin) {
  page.on('pageerror',error=>console.error('Designer page error:',error.message));
  page.on('console',message=>{
    if(message.type()==='error')console.error('Browser error:',message.text());
  });
  page.on('response',response=>{
    if(response.url().startsWith(origin)&&response.status()>=400)console.error('Designer response:',response.status(),response.url());
  });
  page.on('requestfailed',request=>{
    if(request.url().startsWith(origin))console.error('Designer request failed:',request.url(),request.failure()?.errorText);
  });
}
