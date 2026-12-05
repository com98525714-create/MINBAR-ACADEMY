(() => {
  const cfg = window.MINBAR_CONFIG || {};
  let client = null;
  if (window.supabase?.createClient && cfg.SUPABASE_URL && cfg.SUPABASE_ANON_KEY) {
    client = window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY);
  }
  window.MINBAR = { supabase: client };

  const $ = (s, root = document) => root.querySelector(s);
  const message = (form, text, error = false) => {
    const node = $('[data-message]', form);
    if (node) { node.textContent = text; node.style.color = error ? '#b42318' : '#147d55'; }
  };

  document.addEventListener('DOMContentLoaded', async () => {
    document.querySelectorAll('[data-year]').forEach(el => el.textContent = new Date().getFullYear());
    // Tiny, native reveal effect: no animation library and no continuous scroll handlers.
    const motionOK = !window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (motionOK && 'IntersectionObserver' in window) {
      const revealItems = document.querySelectorAll('.section .card, .dash-head, .stats .card, .form-wrap .card');
      revealItems.forEach(el => el.classList.add('motion-ready'));
      const observer = new IntersectionObserver((entries, obs) => {
        entries.forEach(entry => {
          if (entry.isIntersecting) {
            entry.target.classList.add('motion-visible');
            obs.unobserve(entry.target);
          }
        });
      }, { threshold: 0.08, rootMargin: '0px 0px -24px 0px' });
      revealItems.forEach(el => observer.observe(el));
    }
    if (!client) {
      document.querySelectorAll('form[data-auth]').forEach(f => message(f, 'تعذر تحميل مكتبة الربط. تأكد من الاتصال بالإنترنت وإعدادات Supabase.', true));
      return;
    }

    const loginForm = $('form[data-login]');
    if (loginForm) loginForm.addEventListener('submit', async e => {
      e.preventDefault();
      const email = $('[name="email"]', loginForm).value.trim();
      const password = $('[name="password"]', loginForm).value;
      const btn = $('button[type="submit"]', loginForm); btn.disabled = true;
      message(loginForm, 'جارٍ تسجيل الدخول...');
      const { data, error } = await client.auth.signInWithPassword({ email, password });
      if (error) { message(loginForm, error.message, true); btn.disabled = false; return; }
      const { data: profileData } = await client.from('profiles').select('role').eq('id', data.user.id).maybeSingle();
      location.href = profileData?.role === 'teacher' ? 'admin/dashboard.html' : 'student/dashboard.html';
    });

    const registerForm = $('form[data-register]');
    if (registerForm) {
      const stage = $('[name="stage"]', registerForm), section = $('[name="section"]', registerForm), grade = $('[name="grade"]', registerForm);
      const syncFields = () => {
        const secondary = stage.value === 'secondary';
        section.disabled = !secondary;
        if (!secondary) section.value = 'not_applicable';
        else if (section.value === 'not_applicable') section.value = '';
        [...grade.options].forEach(o => { if (o.dataset.stage) o.hidden = o.dataset.stage !== stage.value; });
        grade.value = '';
      };
      stage.addEventListener('change', syncFields); syncFields();
      registerForm.addEventListener('submit', async e => {
        e.preventDefault();
        const full_name = $('[name="full_name"]', registerForm).value.trim();
        const phone = $('[name="phone"]', registerForm).value.trim();
        const email = $('[name="email"]', registerForm).value.trim();
        const password = $('[name="password"]', registerForm).value;
        const stageValue = stage.value;
        const sectionValue = stageValue === 'secondary' ? section.value : 'not_applicable';
        const gradeValue = grade.value;
        if (!stageValue || !gradeValue || (stageValue === 'secondary' && !sectionValue)) { message(registerForm, 'أكمل بيانات المرحلة والصف والقسم بشكل صحيح.', true); return; }
        const btn = $('button[type="submit"]', registerForm); btn.disabled = true;
        message(registerForm, 'جارٍ إنشاء الحساب...');
        const { data, error } = await client.auth.signUp({
          email, password,
          options: { data: { full_name, phone, stage: stageValue, grade: gradeValue, section: sectionValue } }
        });
        if (error) { message(registerForm, error.message, true); btn.disabled = false; return; }
        if (data.session) location.href = 'student/dashboard.html';
        else message(registerForm, 'تم إنشاء الحساب. راجع بريدك الإلكتروني لتأكيد الحساب ثم سجّل الدخول.');
        btn.disabled = false;
      });
    }

    // Password recovery: request a one-time email link.
    const recoveryRedirect = () => new URL('reset-password.html', location.href).href;
    const forgotForm = $('form[data-forgot-password]');
    if (forgotForm) forgotForm.addEventListener('submit', async e => {
      e.preventDefault(); const btn = $('button[type="submit"]', forgotForm); btn.disabled = true;
      message(forgotForm, 'جارٍ إرسال رابط الاستعادة...');
      const email = $('[name="email"]', forgotForm).value.trim();
      const { error } = await client.auth.resetPasswordForEmail(email, { redirectTo: recoveryRedirect() });
      message(forgotForm, error ? error.message : 'إذا كان البريد مسجلاً، فسيصلك رابط الاستعادة. افحص صندوق الوارد والرسائل غير المرغوب فيها.', !!error);
      btn.disabled = false;
    });

    // Complete password recovery after the user opens the email link.
    const resetForm = $('form[data-reset-password]');
    if (resetForm) {
      const { data: { session } } = await client.auth.getSession();
      if (!session) message(resetForm, 'افتح رابط الاستعادة الذي وصلك على البريد الإلكتروني من نفس المتصفح، ثم حاول مرة أخرى.', true);
      resetForm.addEventListener('submit', async e => {
        e.preventDefault(); const a = $('[name="new_password"]', resetForm).value;
        const b = $('[name="confirm_password"]', resetForm).value;
        if (a.length < 8 || a !== b) { message(resetForm, a !== b ? 'كلمتا المرور غير متطابقتين.' : 'كلمة المرور يجب ألا تقل عن 8 أحرف.', true); return; }
        const btn = $('button[type="submit"]', resetForm); btn.disabled = true;
        const { error } = await client.auth.updateUser({ password: a });
        if (error) message(resetForm, error.message, true);
        else { message(resetForm, 'تم تغيير كلمة المرور بنجاح. يمكنك الآن تسجيل الدخول.', false); setTimeout(() => location.href = 'login.html', 1400); }
        btn.disabled = false;
      });
    }

    // Signed-in student/teacher changes their own password.
    document.querySelectorAll('form[data-change-password]').forEach(form => form.addEventListener('submit', async e => {
      e.preventDefault(); const a = $('[name="new_password"]', form).value; const b = $('[name="confirm_password"]', form).value;
      if (a.length < 8 || a !== b) { message(form, a !== b ? 'كلمتا المرور غير متطابقتين.' : 'كلمة المرور يجب ألا تقل عن 8 أحرف.', true); return; }
      const btn = $('button[type="submit"]', form); btn.disabled = true;
      const { error } = await client.auth.updateUser({ password: a });
      message(form, error ? error.message : 'تم تحديث كلمة مرور حسابك بنجاح.', !!error); btn.disabled = false;
      if (!error) form.reset();
    }));

    // Teacher-only reset of a student's password via a protected Supabase Edge Function.
    const adminResetForm = $('form[data-admin-reset]');
    if (adminResetForm) adminResetForm.addEventListener('submit', async e => {
      e.preventDefault(); const a = $('[name="new_password"]', adminResetForm).value; const b = $('[name="confirm_password"]', adminResetForm).value;
      if (a.length < 8 || a !== b) { message(adminResetForm, a !== b ? 'كلمتا المرور غير متطابقتين.' : 'كلمة المرور يجب ألا تقل عن 8 أحرف.', true); return; }
      const btn = $('button[type="submit"]', adminResetForm); btn.disabled = true; message(adminResetForm, 'جارٍ تنفيذ إعادة التعيين...');
      const { data: { session } } = await client.auth.getSession();
      if (!session) { message(adminResetForm, 'انتهت الجلسة. سجّل الدخول مرة أخرى.', true); btn.disabled = false; return; }
      const { data, error } = await client.functions.invoke('admin-reset-password', { body: { email: $('[name="student_email"]', adminResetForm).value.trim(), password: a } });
      message(adminResetForm, error ? (error.message || 'تعذر تغيير كلمة المرور.') : (data?.message || 'تم تعيين كلمة مرور الطالب.'), !!error);
      if (!error) adminResetForm.reset(); btn.disabled = false;
    });

    const logout = $('[data-logout]');
    if (logout) logout.addEventListener('click', async e => { e.preventDefault(); await client.auth.signOut(); location.href = '../login.html'; });

    const dashboard = $('[data-dashboard]');
    if (dashboard) {
      const { data: { user } } = await client.auth.getUser();
      if (!user) { location.href = '../login.html'; return; }
      const { data: profile } = await client.from('profiles').select('full_name,role,stage,grade,section').eq('id', user.id).maybeSingle();
      if (dashboard.dataset.dashboard === 'admin' && profile?.role !== 'teacher') { location.href = '../student/dashboard.html'; return; }
      if (dashboard.dataset.dashboard === 'student' && profile?.role === 'teacher') { location.href = '../admin/dashboard.html'; return; }
      const name = $('[data-profile-name]'); if (name) name.textContent = profile?.full_name || user.email;
      const path = $('[data-school-path]');
      if (path && profile) {
        const stageName = profile.stage === 'secondary' ? 'الثانوية الأزهرية' : 'الإعدادية الأزهرية';
        const sectionName = profile.section === 'literary' ? 'أدبي' : profile.section === 'scientific' ? 'علمي' : '';
        path.textContent = `${stageName} — الصف ${['الأول','الثاني','الثالث'][Number(profile.grade)-1] || ''} ${sectionName}`;
      }
    }
  });
})();
