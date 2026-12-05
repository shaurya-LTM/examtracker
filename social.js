(() => {
  const cfg = window.PREPTRACK_SUPABASE_CONFIG;
  if (!window.supabase?.createClient || !cfg?.url || !cfg?.publishableKey) return;
  const db = window.supabase.createClient(cfg.url, cfg.publishableKey);
  const nav = document.querySelector('.main-nav');
  const account = document.getElementById('account');
  if (!nav || !account) return;

  const style = document.createElement('style');
  style.textContent = `
    .social-tabs{display:flex;gap:8px;flex-wrap:wrap;margin:24px 0 14px}
    .social-tabs button{border:1px solid var(--line);background:var(--panel);color:var(--muted);padding:9px 13px;border-radius:10px;font-weight:700;font-size:12px}
    .social-tabs button.active{background:var(--soft);border-color:var(--accent);color:var(--accent)}
    .social-view{display:none}.social-view.active{display:block;animation:socialIn .25s ease both}
    @keyframes socialIn{from{opacity:0;transform:translateY(7px)}to{opacity:1;transform:translateY(0)}}
    .social-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px}
    .social-card{background:var(--panel);border:1px solid var(--line);border-radius:16px;padding:18px;min-width:0}
    .social-card h3{margin:0 0 5px;font-size:15px}.social-card p{color:var(--muted);font-size:12px;margin:0 0 14px}
    .social-form{display:flex;gap:8px;flex-wrap:wrap;margin:10px 0}.social-form input,.social-form select{flex:1;min-width:150px;background:var(--bg);border:1px solid var(--line);border-radius:10px;padding:10px;color:var(--ink)}
    .social-list{display:grid;gap:8px}.social-item{display:flex;align-items:center;justify-content:space-between;gap:12px;padding:10px;border:1px solid var(--line);border-radius:11px}
    .social-item strong{display:block;font-size:12px}.social-item small{display:block;color:var(--muted);font-size:10px;margin-top:2px}
    .social-actions{display:flex;gap:6px;flex-wrap:wrap}.social-actions button{border:1px solid var(--line);background:var(--bg);color:var(--ink);border-radius:8px;padding:7px 9px;font-size:10px;font-weight:700}
    .social-actions button.primary{background:var(--accent);color:white;border-color:var(--accent)}
    .social-message{font-size:11px;color:var(--muted);min-height:18px;margin:8px 0}.social-message.error{color:var(--red)}.social-message.ok{color:var(--green)}
    .rank-table{width:100%;border-collapse:collapse;font-size:12px}.rank-table th,.rank-table td{text-align:left;padding:10px 7px;border-bottom:1px solid var(--line)}.rank-table th{color:var(--muted);font-size:10px;text-transform:uppercase}
    .rank-num{color:var(--accent);font-weight:800}.scorebar{height:5px;background:var(--line);border-radius:9px;overflow:hidden;min-width:65px}.scorebar i{display:block;height:100%;background:var(--accent)}
    @media(max-width:720px){.social-grid{grid-template-columns:1fr}.social-item{align-items:flex-start;flex-direction:column}.rank-table{font-size:10px}}
  `;
  document.head.append(style);

  const tabs = [
    ['friends','Friends'],['circles','Study circles'],['leaderboard','Leaderboards'],['profile','Profile & privacy']
  ];
  const tabbar = document.createElement('div');
  tabbar.className = 'social-tabs';
  tabbar.setAttribute('role','tablist');
  tabs.forEach(([id,label],i) => {
    const b=document.createElement('button'); b.type='button'; b.textContent=label;
    b.setAttribute('role','tab'); b.setAttribute('aria-selected',i===0?'true':'false');
    b.addEventListener('click',()=>activate(id)); b.dataset.tab=id; tabbar.append(b);
  });
  const root=document.createElement('section'); root.id='competitive';
  root.innerHTML = `
    <div class="social-view active" data-view="friends">
      <div class="social-grid">
        <article class="social-card"><h3>Find KIET students</h3><p>Search by public username. Email addresses and roll numbers are never shown.</p>
          <form class="social-form" id="studentSearch"><input id="studentQuery" minlength="3" placeholder="Search username (3+ characters)" required><button class="btn primary">Search</button></form>
          <div class="social-message" id="searchMsg" role="status"></div><div class="social-list" id="studentResults"></div>
        </article>
        <article class="social-card"><h3>Friend activity</h3><p>Manage incoming requests, sent requests and accepted friends.</p>
          <div class="social-message" id="friendMsg" role="status"></div><div class="social-list" id="friendList"></div>
        </article>
      </div>
    </div>
    <div class="social-view" data-view="circles">
      <div class="social-grid">
        <article class="social-card"><h3>Create a private circle</h3><p>Invite codes are hashed in the database and expire after seven days.</p>
          <form class="social-form" id="createCircle"><input id="circleName" placeholder="Circle name" maxlength="60" required><button class="btn primary">Create</button></form>
          <div class="social-message" id="circleCreateMsg" role="status"></div>
          <form class="social-form" id="joinCircle"><input id="inviteCode" placeholder="Enter invite code" required><button class="btn">Join circle</button></form>
          <div class="social-message" id="circleJoinMsg" role="status"></div>
        </article>
        <article class="social-card"><h3>Your circles</h3><p>Open a circle to see its members or ranking.</p><div class="social-list" id="circleList"></div></article>
      </div>
    </div>
    <div class="social-view" data-view="leaderboard">
      <article class="social-card"><h3>PrepTrack rankings</h3><p>Scores are calculated from completed syllabus topics by the database. Branches are compared by completion percentage.</p>
        <div class="social-form"><select id="rankScope"><option value="college">College</option><option value="branch">My branch</option><option value="friends">Friends</option><option value="circle">Study circle</option></select><select id="rankCircle"><option value="">Choose a circle</option></select><button class="btn primary" id="loadRanks">Load rankings</button></div>
        <div class="social-message" id="rankMsg" role="status"></div><div id="rankResults"></div>
      </article>
    </div>
    <div class="social-view" data-view="profile">
      <div class="social-grid">
        <article class="social-card"><h3>Public profile</h3><p>Choose a username so friends can find you. Your email and roll number stay private.</p>
          <form id="profileForm">
            <div class="social-form"><input id="profileUsername" placeholder="Username (3–24 letters, numbers or _) " minlength="3" maxlength="24" required></div>
            <div class="social-form"><input id="profileName" placeholder="Display name" maxlength="80"></div>
            <div class="social-form"><select id="profileBranch"><option value="">Select branch</option><option value="AMIA">AMIA</option><option value="CS">CS</option><option value="CSE">CSE</option><option value="CSE-AI-AIML">CSE (AI/AIML)</option><option value="CSE-CS">CSE (Cyber Security)</option><option value="CSE-DS">CSE (Data Science)</option><option value="CSIT">CSIT</option><option value="ECE">ECE</option><option value="ECE-VLSI">ECE (VLSI)</option><option value="EEE">EEE</option><option value="ELCE">ELCE</option><option value="IT">IT</option><option value="ME">ME</option></select><select id="profileSemester"><option value="1">Semester 1</option><option value="2">Semester 2</option><option value="3">Semester 3</option><option value="4">Semester 4</option><option value="5">Semester 5</option><option value="6">Semester 6</option><option value="7">Semester 7</option><option value="8">Semester 8</option></select></div>
            <label class="topic"><input id="leaderboardVisible" type="checkbox" checked><span>Show my profile on student search and leaderboards</span></label>
            <div class="social-form"><button class="btn primary">Save profile</button></div>
          </form><div class="social-message" id="profileMsg" role="status"></div>
        </article>
        <article class="social-card"><h3>Privacy basics</h3><p>Leaderboard visibility is optional. Public surfaces show username, display name, branch and preparation percentage only. Your KIET email and full roll number are never returned by the discovery or ranking APIs.</p></article>
      </div>
    </div>`;
  account.insertAdjacentElement('afterend',tabbar);
  tabbar.insertAdjacentElement('afterend',root);
  tabs.forEach(([id,label])=>{const a=document.createElement('a');a.href='#competitive';a.textContent=label;a.dataset.socialNav=id;nav.append(a);});
  function activate(id){
    root.querySelectorAll('.social-view').forEach(v=>v.classList.toggle('active',v.dataset.view===id));
    tabbar.querySelectorAll('button').forEach(b=>{const active=b.dataset.tab===id;b.classList.toggle('active',active);b.setAttribute('aria-selected',String(active));});
    if(id==='friends') loadFriends(); if(id==='circles') loadCircles(); if(id==='profile') loadProfile();
  }
  nav.addEventListener('click',e=>{const a=e.target.closest('[data-social-nav]');if(a){e.preventDefault();activate(a.dataset.socialNav);root.scrollIntoView({behavior:'smooth',block:'start'});}});
  const $=id=>document.getElementById(id);
  const msg=(id,text,kind='')=>{const el=$(id);if(el){el.textContent=text;el.className='social-message '+kind;}};
  const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  async function session(){const {data,error}=await db.auth.getSession();if(error)throw error;if(!data.session)throw new Error('Sign in to use the competitive features.');return data.session.user;}
  async function rpc(name,args){await session();const {data,error}=await db.rpc(name,args);if(error)throw error;return data;}
  async function loadFriends(){
    try{const rows=await rpc('get_friendships',{});$('friendList').innerHTML=rows.length?rows.map(r=>`<div class="social-item"><div><strong>@${esc(r.username||'student')}</strong><small>${esc(r.display_name||'KIET student')} · ${esc(r.branch_id||'Branch not set')} · ${esc(r.status)}</small></div><div class="social-actions">${r.status==='pending'&&r.direction==='incoming'?`<button class="primary" data-friend-accept="${r.request_id}">Accept</button><button data-friend-reject="${r.request_id}">Decline</button>`:r.status==='accepted'? `<button data-friend-remove="${r.user_id}">Remove</button>`:'<small>Waiting for response</small>'}</div></div>`).join(''):'<small>No friend requests or friends yet.</small>';
    }catch(e){$('friendList').textContent=e.message;}}
  $('studentSearch').addEventListener('submit',async e=>{e.preventDefault();try{msg('searchMsg','Searching…');const rows=await rpc('search_students',{p_query:$('studentQuery').value.trim()});$('studentResults').innerHTML=rows.length?rows.map(r=>`<div class="social-item"><div><strong>@${esc(r.username)}</strong><small>${esc(r.display_name||'KIET student')} · ${esc(r.branch_id||'Branch not set')} · ${r.progress_percent}% complete</small></div><div class="social-actions"><button class="primary" data-add-friend="${esc(r.username)}">Add friend</button></div></div>`).join(''):'<small>No discoverable usernames found. Try at least three characters.</small>';msg('searchMsg','Search complete.');}catch(err){msg('searchMsg',err.message,'error');}});
  $('friendList').addEventListener('click',async e=>{const b=e.target.closest('button');if(!b)return;try{if(b.dataset.friendAccept)await rpc('respond_friend_request',{p_request_id:b.dataset.friendAccept,p_accept:true});if(b.dataset.friendReject)await rpc('respond_friend_request',{p_request_id:b.dataset.friendReject,p_accept:false});if(b.dataset.friendRemove)await rpc('remove_friend',{p_friend_id:b.dataset.friendRemove});await loadFriends();}catch(err){msg('friendMsg',err.message,'error');}});
  $('studentResults').addEventListener('click',async e=>{const b=e.target.closest('[data-add-friend]');if(!b)return;try{await rpc('send_friend_request',{p_username:b.dataset.addFriend});b.disabled=true;b.textContent='Request sent';msg('searchMsg','Friend request sent.','ok');await loadFriends();}catch(err){msg('searchMsg',err.message,'error');}});
  $('createCircle').addEventListener('submit',async e=>{e.preventDefault();try{const data=await rpc('create_study_circle',{p_name:$('circleName').value.trim(),p_description:null});const item=data?.[0];msg('circleCreateMsg',item?'Circle created. Invite code (shown once): '+item.invite_code:'Circle created, but no invite code was returned.','ok');$('circleName').value='';await loadCircles();}catch(err){msg('circleCreateMsg',err.message,'error');}});
  $('joinCircle').addEventListener('submit',async e=>{e.preventDefault();try{await rpc('join_study_circle',{p_invite_code:$('inviteCode').value.trim()});$('inviteCode').value='';msg('circleJoinMsg','Joined the circle.','ok');await loadCircles();}catch(err){msg('circleJoinMsg',err.message,'error');}});
  async function loadCircles(){try{const rows=await rpc('get_my_circles',{});$('circleList').innerHTML=rows.length?rows.map(c=>`<div class="social-item"><div><strong>${esc(c.name)}</strong><small>${esc(c.role)} · ${c.member_count} members</small></div><div class="social-actions"><button data-circle-members="${c.circle_id}">Members</button><button data-circle-rank="${c.circle_id}">Rankings</button>${c.role==='owner'?'<button data-circle-rotate="'+c.circle_id+'">New invite</button>':'<button data-circle-leave="'+c.circle_id+'">Leave</button>'}</div><div class="social-message" id="circleDetail-${c.circle_id}"></div></div>`).join(''):'<small>No circles yet. Create one or join with an invite code.</small>';const sel=$('rankCircle');sel.innerHTML='<option value="">Choose a circle</option>'+rows.map(c=>`<option value="${c.circle_id}">${esc(c.name)}</option>`).join('');}catch(e){$('circleList').textContent=e.message;}}
  $('circleList').addEventListener('click',async e=>{const b=e.target.closest('button');if(!b)return;const id=b.dataset.circleMembers||b.dataset.circleRank||b.dataset.circleRotate||b.dataset.circleLeave;if(!id)return;const detail=$('circleDetail-'+id);try{if(b.dataset.circleMembers){const rows=await rpc('get_circle_members',{p_circle_id:id});detail.textContent=rows.map(x=>'@'+x.username+' ('+(x.branch_id||'branch unset')+')').join(' · ')||'No members';}if(b.dataset.circleRank){$('rankScope').value='circle';$('rankCircle').value=id;activate('leaderboard');await loadRanks();}if(b.dataset.circleRotate){const code=await rpc('rotate_circle_invite',{p_circle_id:id});detail.textContent='New invite code (shown once): '+code;}if(b.dataset.circleLeave){await rpc('leave_study_circle',{p_circle_id:id});await loadCircles();}}catch(err){if(detail)detail.textContent=err.message;else msg('circleJoinMsg',err.message,'error');}});
  async function loadRanks(){try{const scope=$('rankScope').value,circle=$('rankCircle').value;if(scope==='circle'&&!circle)throw new Error('Choose a circle first.');msg('rankMsg','Calculating rankings…');const rows=await rpc('get_leaderboard',{p_scope:scope,p_circle_id:scope==='circle'?circle:null});$('rankResults').innerHTML=rows.length?`<table class="rank-table"><thead><tr><th>Rank</th><th>Student</th><th>Branch</th><th>Progress</th><th>Topics</th></tr></thead><tbody>${rows.map(r=>`<tr><td class="rank-num">#${r.rank}</td><td><strong>@${esc(r.username)}</strong><br><small>${esc(r.display_name||'')}</small></td><td>${esc(r.branch_id||'—')}</td><td><strong>${r.progress_percent}%</strong><div class="scorebar"><i style="width:${r.progress_percent}%"></i></div></td><td>${r.completed_topics}/${r.total_topics}</td></tr>`).join('')}</tbody></table>`:'<small>No eligible ranked students yet. Rankings appear after syllabus topics are imported and users track progress.</small>';msg('rankMsg','Rankings updated.');}catch(err){msg('rankMsg',err.message,'error');}}
  $('loadRanks').addEventListener('click',loadRanks);
  $('rankScope').addEventListener('change',()=>{$('rankCircle').disabled=$('rankScope').value!=='circle';});
  async function loadProfile(){try{const user=await session();const {data,error}=await db.from('profiles').select('username,display_name,branch_id,semester,leaderboard_visible').eq('id',user.id).maybeSingle();if(error)throw error;if(data){$('profileUsername').value=data.username||'';$('profileName').value=data.display_name||'';$('profileBranch').value=data.branch_id||'';$('profileSemester').value=String(data.semester||1);$('leaderboardVisible').checked=data.leaderboard_visible!==false;}}catch(e){msg('profileMsg',e.message,'error');}}
  $('profileForm').addEventListener('submit',async e=>{e.preventDefault();try{const user=await session(),username=$('profileUsername').value.trim();if(!/^[a-zA-Z0-9_]{3,24}$/.test(username))throw new Error('Username must be 3–24 letters, numbers or underscores.');const payload={id:user.id,username,display_name:$('profileName').value.trim(),branch_id:$('profileBranch').value||null,semester:Number($('profileSemester').value),leaderboard_visible:$('leaderboardVisible').checked};const {error}=await db.from('profiles').upsert(payload,{onConflict:'id'});if(error)throw error;msg('profileMsg','Profile saved.','ok');}catch(err){msg('profileMsg',err.message,'error');}});
  const originalAuth=$('authStatus');
  if(originalAuth){const observer=new MutationObserver(()=>{const signed=originalAuth.textContent.toLowerCase().includes('signed in');if(!signed){$('studentResults').innerHTML='';$('friendList').textContent='Sign in to load your friends.';$('circleList').textContent='Sign in to load your circles.';}});observer.observe(originalAuth,{childList:true,subtree:true,characterData:true});}
  $('rankScope').dispatchEvent(new Event('change'));
  loadFriends();loadCircles();
})();