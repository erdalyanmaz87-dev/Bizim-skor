(function(root,factory){const api=factory();if(typeof module==='object')module.exports=api;else root.BizimSkorMobileAccount=api})(typeof window!=='undefined'?window:globalThis,function(){
  'use strict';
  const messages={invalid_credentials:'E-posta / oyuncu adı veya şifre hatalı.',invalid_player_credentials:'Mevcut oyuncu adı veya eski PIN hatalı.',rate_limited:'Çok fazla deneme yapıldı. Bir süre sonra tekrar deneyin.',email_service_unavailable:'E-posta gönderimi henüz hazır değil. Mevcut test hesabınızla devam edebilirsiniz.',email_confirmation_required:'E-posta doğrulaması yapılandırılmadan hesap açılamaz.',name_unavailable:'Bu oyuncu adı kullanılıyor. Mevcut hesabınızı bağlayın veya başka bir ad seçin.',player_already_linked:'Bu oyuncu başka bir e-posta hesabına bağlı.',account_already_linked:'E-posta hesabınız zaten bir oyuncuya bağlı.',email_not_verified:'Önce e-postanızı doğrulayın.',auth_service_unavailable:'Hesap hizmetine şu anda ulaşılamıyor.'};
  function error(code){return new Error(messages[code]||'İşlem tamamlanamadı. Bilgilerinizi kontrol edip tekrar deneyin.')}
  function validatePassword(password){if(typeof password!=='string'||password.length<8||password.length>256)throw new Error('Şifre 8–256 karakter olmalıdır.');return password}
  function normalizeName(name){const value=String(name||'').trim().replace(/\s+/g,' ');if(!/^[\p{L}\p{N}_. -]{3,30}$/u.test(value))throw new Error('Oyuncu adı 3–30 harf, rakam, boşluk, nokta, alt çizgi veya tire içermelidir.');return value}
  function create({client,gateway,storage,deviceId,isGooglePlay=async()=>false,onPlayer=()=>{},onLogout=()=>{}}){
    const legacy={name:storage.getItem('bizimSkorName'),token:storage.getItem('bizimSkorFriendToken')};
    function currentLegacy(){legacy.name=storage.getItem('bizimSkorName');legacy.token=storage.getItem('bizimSkorFriendToken');return legacy}
    let recoveryVerified=false;
    async function rpc(name,args={}){const result=await client.rpc(name,args);if(result.error)throw error(result.error.code);if(result.data?.error)throw error(result.data.error);return result.data}
    async function request(body){const result=await gateway(body);if(result.error)throw error(result.error);return result}
    async function bridge(){const data=await rpc('mobile_issue_player_session',{p_device_id:deviceId()});if(!data?.token||!data.player_name)throw error('invalid_session');storage.setItem('bizimSkorName',data.player_name);storage.setItem('bizimSkorFriendToken',data.token);await onPlayer(data);return data}
    async function status(){return rpc('mobile_account_status')}
    async function restore(){const {data,error:failure}=await client.auth.getSession();if(failure)throw error('auth_service_unavailable');if(!data?.session)return {signedIn:false};if(!data.session.user?.email_confirmed_at)return {signedIn:false};const state=await status();if(state.linked)await bridge();return {...state,signedIn:true,email:data.session.user.email}}
    return {
      get legacy(){return currentLegacy()},validatePassword,normalizeName,status,bridge,restore,
      async login(identifier,password){validatePassword(password);const result=await request({action:'login',identifier:String(identifier).trim(),password});const session=result.session;if(!session?.user?.email_confirmed_at)throw error('email_not_verified');const set=await client.auth.setSession({access_token:session.access_token,refresh_token:session.refresh_token});if(set.error)throw error('auth_service_unavailable');return restore()},
      async signup(email,password,name,existing=false){validatePassword(password);name=existing?'Mevcut oyuncu':normalizeName(name);await request({action:'signup',email:String(email).trim(),password,name});return {needsConfirmation:true}},
      async verify(email,token,type='signup'){if(!['signup','recovery'].includes(type))throw error('invalid_request');const q=await client.auth.verifyOtp({email:String(email).trim(),token:String(token).trim(),type});if(q.error||!q.data?.session?.user?.email_confirmed_at)throw new Error('Kod doğrulanamadı veya süresi doldu.');if(type==='recovery'){recoveryVerified=true;return {recovery:true}}return restore()},
      async recover(email){await request({action:'recover',email:String(email).trim()});return {accepted:true}},
      async resetPassword(password){validatePassword(password);if(!recoveryVerified)throw new Error('Önce e-posta kurtarma kodunu doğrulayın.');const q=await client.auth.updateUser({password});if(q.error&&q.error.code!=='same_password')throw error('auth_service_unavailable');recoveryVerified=false;const state=await restore();return {...state,passwordUnchanged:q.error?.code==='same_password'}},
      async changePassword(current,password){validatePassword(password);const q=await client.auth.getUser();if(q.error||!q.data.user?.email)throw error('email_not_verified');const proof=await client.auth.signInWithPassword({email:q.data.user.email,password:current});if(proof.error)throw error('invalid_credentials');const update=await client.auth.updateUser({password});if(update.error)throw error('auth_service_unavailable');return true},
      async link(name,pin){name=String(name||'').trim();if(!name||name.length>100)throw new Error('Mevcut oyuncu adınızı yazın.');const proof=currentLegacy();await rpc('mobile_link_player',{p_name:name,p_pin:pin||null,p_legacy_token:proof.name?.toLocaleLowerCase('tr-TR')===name.toLocaleLowerCase('tr-TR')?proof.token:null,p_device_id:deviceId()});return bridge()},
      async createPlayer(name){
        const playerName=normalizeName(name);
        const create=await isGooglePlay() ? 'mobile_create_google_play_player' : 'mobile_create_player';
        await rpc(create,{p_name:playerName,p_device_id:deviceId()});
        return bridge();
      },
      requestDeletion(reason){return rpc('mobile_request_account_deletion',{p_reason:String(reason||'').slice(0,500)})},
      cancelDeletion(){return rpc('mobile_cancel_account_deletion')},
      async legacyResetPin(){throw new Error('PIN yenilemek için bağlı e-posta hesabını doğrulayın. E-postanız bağlı değilse yönetici desteği alın.')},
      async resetPin(pin){
        if(!/^\d{4}$/.test(String(pin||'')))throw new Error('PIN 4 rakam olmalıdır.');
        if(!recoveryVerified)throw new Error('Önce e-posta kurtarma kodunu doğrulayın.');
        const before={name:storage.getItem('bizimSkorName'),token:storage.getItem('bizimSkorFriendToken')};
        const ok=await rpc('reset_player_pin_with_email',{p_new_pin:pin});
        if(ok!==true)throw new Error('Bu e-postayla PIN yenileme tamamlanamadı. Yönetici desteği alın.');
        recoveryVerified=false;
        if(before.name===storage.getItem('bizimSkorName')&&before.token===storage.getItem('bizimSkorFriendToken')){storage.removeItem('bizimSkorName');storage.removeItem('bizimSkorFriendToken');await onLogout()}
        return true;
      },
      async legacyDeletion(cancel=false){const token=storage.getItem('bizimSkorFriendToken');if(!token)throw new Error('Önce test hesabınıza giriş yapın.');return rpc('create_support_request',{p_token:token,p_category:'other',p_message:cancel?'HESAP SİLME TALEBİ İPTALİ — Oyuncu önceki silme talebini geri çekiyor. Lütfen bekleyen talebi kontrol ederek kapatın.':'HESAP SİLME TALEBİ — Oyuncu Android test uygulamasından hesabının ve ilgili kişisel verilerinin silinmesini istiyor. Hesap sahipliği mevcut oyun oturumuyla doğrulandı. Manuel inceleme gerekiyor; otomatik silme yapılmadı.'})},
      async logout(){const q=await client.auth.signOut();if(q.error)throw error('auth_service_unavailable');legacy.name=null;legacy.token=null;storage.removeItem('bizimSkorName');storage.removeItem('bizimSkorFriendToken');await onLogout()}
    };
  }
  return {create,validatePassword,normalizeName};
});
