document.addEventListener("DOMContentLoaded", () => {
 const form=document.getElementById("register-form"),msg=document.getElementById("form-message"),btn=form.querySelector("button[type=submit]");
 const keys=["promoter","initiator","contributor","maker","teacher"];let points=Object.fromEntries(keys.map(k=>[k,2]));
 const total=()=>keys.reduce((n,k)=>n+points[k],0);
 function paint(){keys.forEach(k=>{const out=document.getElementById("points-"+k);if(out)out.textContent=points[k];});const t=document.getElementById('starter-points');if(t){t.textContent=`${total()} / 10 POINTS ALLOCATED`;t.classList.toggle('complete',total()===10);}}
 document.querySelectorAll('.point-adjust').forEach(b=>b.addEventListener('click',()=>{const k=b.dataset.key,delta=Number(b.dataset.change);if(delta<0&&points[k]===0)return;if(delta>0&&total()>=10)return;points[k]+=delta;paint();}));paint();
 form.addEventListener("submit",async e=>{
  e.preventDefault();if(!window.supabaseClient){msg.textContent="Connect Supabase first: add your project URL and publishable key to config.js.";return;}
  if(total()!==10){msg.textContent="Please allocate all 10 starting points before joining.";msg.className="error";return;}
  const interests=[...form.querySelectorAll('input[name="interests"]:checked')].map(x=>x.value);
  const values=Object.fromEntries(["name","location","introduction","contribution"].map(k=>[k,form.elements[k].value.trim()]));
  const metadata={...values,location_lat:form.elements.location_lat.value||null,location_lng:form.elements.location_lng.value||null,interests};keys.forEach(k=>metadata['competency_'+k]=points[k]);
  btn.disabled=true;btn.textContent="Creating your character…";
  const {error}=await window.supabaseClient.auth.signUp({email:form.elements.email.value.trim(),password:form.elements.password.value,options:{emailRedirectTo:location.origin+"/profile.html",data:metadata}});
  btn.disabled=false;btn.textContent="Join the commons ↗";
  if(error){msg.textContent=error.message;msg.className="error";return;}
  msg.textContent="Thanks for joining. Check your email for a confirmation link. Your character will appear once your email is confirmed.";msg.className="success";
 });
});
