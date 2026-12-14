const {
  CERTIFICATIONS,
  CONFIG,
  EDUCATION_ITEMS,
  EXPERIENCE_ROLES,
  FEATURED_PROJECTS,
  SERVICES,
  SKILL_CATEGORIES,
  SOCIAL_LINKS,
} = window.PORTFOLIO_DATA;

/**
 * Safely creates an element with optional className and textContent.
 */
function el(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

/**
 * Opens an accessible dialog explaining how to populate an editable placeholder URL.
 */
function openPlaceholderModal(label, configKey) {
  const modal = document.getElementById('placeholder-modal');
  const title = document.getElementById('modal-title');
  const body = document.getElementById('modal-body');
  if (!modal || !title || !body) return;

  title.textContent = `${label} — Editable Placeholder`;
  body.textContent = `This ${label} link is currently an editable placeholder. To activate the live link, open portfolio/js/data.js and set "${configKey}" to your live URL.`;
  modal.hidden = false;
  document.getElementById('modal-ok-btn')?.focus();
}

function createLinkOrPlaceholder(item, className) {
  if (item.url) {
    const a = el('a', className, item.label);
    a.href = item.url;
    a.target = '_blank';
    a.rel = 'noopener noreferrer';
    return a;
  }

  const btn = el('button', className);
  btn.type = 'button';
  btn.appendChild(document.createTextNode(item.label + ' '));
  btn.appendChild(el('span', 'placeholder-tag', 'Placeholder'));
  btn.addEventListener('click', () => openPlaceholderModal(item.label, item.configKey));
  return btn;
}

function renderSocialLinks(containerId) {
  const container = document.getElementById(containerId);
  if (!container) return;

  SOCIAL_LINKS.forEach((social) => {
    container.appendChild(createLinkOrPlaceholder(social, 'social-pill'));
  });
}

function renderSkills() {
  const grid = document.getElementById('skills-grid');
  if (!grid) return;

  SKILL_CATEGORIES.forEach((cat) => {
    const card = el('article', 'skill-card glass-card reveal');

    const header = el('div', 'skill-card-header');
    header.appendChild(el('span', 'skill-icon', cat.code));
    header.appendChild(el('h3', 'skill-category', cat.title));
    card.appendChild(header);

    const tags = el('div', 'skill-tags');
    cat.items.forEach((skill) => {
      tags.appendChild(el('span', 'skill-chip', skill));
    });
    card.appendChild(tags);

    grid.appendChild(card);
  });
}

function renderProjects() {
  const grid = document.getElementById('projects-grid');
  if (!grid) return;

  FEATURED_PROJECTS.forEach((project) => {
    const card = el('article', 'project-card glass-card reveal');

    const media = el('div', 'project-media');
    const img = document.createElement('img');
    img.src = project.image;
    img.alt = project.imageAlt;
    img.loading = 'lazy';
    img.decoding = 'async';
    media.appendChild(img);
    media.appendChild(el('span', 'project-badge', project.number));
    card.appendChild(media);

    const body = el('div', 'project-body');
    body.appendChild(el('span', 'project-kicker', project.kicker));
    body.appendChild(el('h3', 'project-title', project.title));
    body.appendChild(el('p', 'project-desc', project.description));

    if (project.features?.length) {
      const list = el('ul', 'project-features');
      project.features.forEach((feat) => {
        list.appendChild(el('li', '', feat));
      });
      body.appendChild(list);
    }

    const techWrap = el('div', 'project-tech');
    project.technologies.forEach((tech) => {
      techWrap.appendChild(el('span', 'tech-tag', tech));
    });
    body.appendChild(techWrap);

    if (project.links?.length) {
      const linksWrap = el('div', 'project-links');
      project.links.forEach((link) => {
        const cls = link.variant === 'live' ? 'project-link-btn project-link-btn--live' : 'project-link-btn';
        linksWrap.appendChild(createLinkOrPlaceholder(link, cls));
      });
      body.appendChild(linksWrap);
    }

    card.appendChild(body);
    grid.appendChild(card);
  });
}

function renderExperience() {
  const timeline = document.getElementById('experience-timeline');
  if (!timeline) return;

  EXPERIENCE_ROLES.forEach((role) => {
    const item = el('article', 'timeline-item glass-card reveal');
    item.appendChild(el('span', 'timeline-dot'));

    const header = el('div', 'timeline-header');
    header.appendChild(el('h3', 'timeline-role', `${role.code}: ${role.title}`));
    header.appendChild(el('span', 'timeline-period', role.period));
    item.appendChild(header);

    const orgText = role.badge ? `${role.organization} · ${role.badge}` : role.organization;
    item.appendChild(el('p', 'timeline-org', orgText));

    const list = el('ul', 'timeline-list');
    role.responsibilities.forEach((resp) => {
      list.appendChild(el('li', '', resp));
    });
    item.appendChild(list);

    timeline.appendChild(item);
  });
}

function renderCertifications() {
  const grid = document.getElementById('certs-grid');
  if (!grid) return;

  CERTIFICATIONS.forEach((cert) => {
    const card = el('article', 'cert-card glass-card reveal');
    card.appendChild(el('span', 'cert-badge', cert.badge));
    card.appendChild(el('h3', 'cert-title', cert.title));
    card.appendChild(el('p', 'cert-issuer', cert.issuer));

    const linkItem = {
      label: 'View Credential',
      url: cert.credentialUrl,
      configKey: cert.configKey,
    };
    card.appendChild(createLinkOrPlaceholder(linkItem, 'project-link-btn'));
    grid.appendChild(card);
  });
}

function renderEducation() {
  const grid = document.getElementById('education-grid');
  if (!grid) return;

  EDUCATION_ITEMS.forEach((edu) => {
    const card = el('article', 'edu-card glass-card reveal');
    card.appendChild(el('span', 'cert-badge', edu.level));
    card.appendChild(el('h3', 'edu-title', edu.title));
    card.appendChild(el('p', 'edu-school', edu.institution));

    const meta = el('div', 'edu-meta');
    edu.badges.forEach((b) => {
      meta.appendChild(el('span', 'edu-pill', b));
    });
    card.appendChild(meta);

    grid.appendChild(card);
  });
}

function renderServices() {
  const grid = document.getElementById('services-grid');
  if (!grid) return;

  SERVICES.forEach((service) => {
    const card = el('article', 'service-card glass-card reveal');
    card.appendChild(el('span', 'service-number', service.number));
    card.appendChild(el('h3', 'service-title', service.title));
    card.appendChild(el('p', 'service-desc', service.description));
    grid.appendChild(card);
  });
}

function initNavigation() {
  const menuBtn = document.getElementById('mobile-menu-btn');
  const mobileNav = document.getElementById('mobile-nav');
  if (menuBtn && mobileNav) {
    menuBtn.addEventListener('click', () => {
      const expanded = menuBtn.getAttribute('aria-expanded') === 'true';
      menuBtn.setAttribute('aria-expanded', String(!expanded));
      mobileNav.hidden = expanded;
    });

    mobileNav.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => {
        menuBtn.setAttribute('aria-expanded', 'false');
        mobileNav.hidden = true;
      });
    });
  }

  // Highlight active section in desktop navigation
  const navLinks = Array.from(document.querySelectorAll('.desktop-nav .nav-link:not(.nav-link--cta)'));
  const sections = navLinks
    .map((link) => document.querySelector(link.getAttribute('href')))
    .filter(Boolean);

  if ('IntersectionObserver' in window && sections.length) {
    const navObserver = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            const id = `#${entry.target.id}`;
            navLinks.forEach((l) => {
              l.classList.toggle('is-active', l.getAttribute('href') === id);
            });
          }
        });
      },
      { rootMargin: '-35% 0px -55% 0px' }
    );
    sections.forEach((sec) => navObserver.observe(sec));
  }
}

function initScrollReveal() {
  const revealNodes = document.querySelectorAll('.reveal');
  if (!('IntersectionObserver' in window)) {
    revealNodes.forEach((node) => node.classList.add('is-visible'));
    return;
  }

  const observer = new IntersectionObserver(
    (entries, obs) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add('is-visible');
          obs.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.12 }
  );

  revealNodes.forEach((node) => observer.observe(node));
}

function initModal() {
  const modal = document.getElementById('placeholder-modal');
  const closeBtn = document.getElementById('modal-close-btn');
  const okBtn = document.getElementById('modal-ok-btn');
  if (!modal) return;

  const closeModal = () => {
    modal.hidden = true;
  };

  closeBtn?.addEventListener('click', closeModal);
  okBtn?.addEventListener('click', closeModal);
  modal.addEventListener('click', (e) => {
    if (e.target === modal) closeModal();
  });
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !modal.hidden) closeModal();
  });
}

function initContactForm() {
  const form = document.getElementById('contact-form');
  const statusEl = document.getElementById('form-status');
  const copyBtn = document.getElementById('copy-email-btn');
  const servicesCta = document.getElementById('services-cta-btn');
  const subjectInput = document.getElementById('contact-subject');

  if (servicesCta && subjectInput) {
    servicesCta.addEventListener('click', () => {
      if (!subjectInput.value) {
        subjectInput.value = 'AI & Machine Learning Solutions';
      }
    });
  }

  if (copyBtn && statusEl) {
    copyBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(CONFIG.email);
        statusEl.classList.remove('is-error');
        statusEl.textContent = `Copied ${CONFIG.email} to clipboard.`;
      } catch {
        statusEl.classList.remove('is-error');
        statusEl.textContent = `Email: ${CONFIG.email}`;
      }
    });
  }

  if (!form || !statusEl) return;

  const setError = (fieldId, errorId, message) => {
    const field = document.getElementById(fieldId);
    const err = document.getElementById(errorId);
    if (field) field.setAttribute('aria-invalid', message ? 'true' : 'false');
    if (err) err.textContent = message;
  };

  form.addEventListener('submit', async (e) => {
    e.preventDefault();

    const name = document.getElementById('contact-name').value.trim();
    const email = document.getElementById('contact-email').value.trim();
    const subject = document.getElementById('contact-subject').value.trim();
    const message = document.getElementById('contact-message').value.trim();

    let valid = true;

    if (name.length < 2) {
      setError('contact-name', 'error-name', 'Please enter your name (at least 2 characters).');
      valid = false;
    } else {
      setError('contact-name', 'error-name', '');
    }

    const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
    if (!emailRegex.test(email)) {
      setError('contact-email', 'error-email', 'Please enter a valid email address.');
      valid = false;
    } else {
      setError('contact-email', 'error-email', '');
    }

    if (!subject) {
      setError('contact-subject', 'error-subject', 'Please select a topic or project area.');
      valid = false;
    } else {
      setError('contact-subject', 'error-subject', '');
    }

    if (message.length < 10) {
      setError('contact-message', 'error-message', 'Please enter a message of at least 10 characters.');
      valid = false;
    } else {
      setError('contact-message', 'error-message', '');
    }

    if (!valid) {
      statusEl.classList.add('is-error');
      statusEl.textContent = 'Please fix the highlighted fields before submitting.';
      return;
    }

    statusEl.classList.remove('is-error');

    // Configured HTTP endpoint if provided in js/data.js
    if (CONFIG.contactFormEndpoint) {
      try {
        statusEl.textContent = 'Sending your inquiry...';
        const res = await fetch(CONFIG.contactFormEndpoint, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
          body: JSON.stringify({ name, email, subject, message }),
        });
        if (!res.ok) throw new Error('Submission failed');
        statusEl.textContent = 'Thank you! Your message has been sent.';
        form.reset();
        return;
      } catch {
        statusEl.classList.add('is-error');
        statusEl.textContent = `Could not reach form endpoint. Please email ${CONFIG.email} directly.`;
        return;
      }
    }

    // Default configured method: structured mailto: draft
    const mailSubject = encodeURIComponent(`[Portfolio Inquiry] ${subject} — ${name}`);
    const mailBody = encodeURIComponent(
      `Name: ${name}\nEmail: ${email}\nTopic: ${subject}\n\nMessage:\n${message}`
    );
    window.location.href = `mailto:${CONFIG.email}?subject=${mailSubject}&body=${mailBody}`;
    statusEl.textContent = `Opening your email client to send this inquiry to ${CONFIG.email}.`;
  });
}

function init() {
  renderSocialLinks('hero-socials');
  renderSocialLinks('contact-socials');
  renderSkills();
  renderProjects();
  renderExperience();
  renderCertifications();
  renderEducation();
  renderServices();

  initNavigation();
  initScrollReveal();
  initModal();
  initContactForm();
}

document.addEventListener('DOMContentLoaded', init);
