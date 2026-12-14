/**
 * Portfolio Data Configuration for Irfan Khan J
 * ---------------------------------------------
 * Update the empty URL strings below with your live profile, repository,
 * credential, or form-endpoint URLs when ready.
 */

const PORTFOLIO_DATA = {
  CONFIG: {
    email: 'irfankhanjaffer@gmail.com',
    phone: '+91 70927 68612',
    location: 'Chennai, Tamil Nadu, India.',
    // Optional: Add a Formspree/Web3Forms endpoint URL to enable direct HTTP form submission.
    // When empty, the contact form validates and opens a pre-filled mailto: draft.
    contactFormEndpoint: '',
  },

  SOCIAL_LINKS: [
    {
      id: 'linkedin',
      label: 'LinkedIn',
      url: '', // Editable placeholder: e.g. 'https://www.linkedin.com/in/your-handle'
      configKey: 'SOCIAL_LINKS[0].url',
    },
    {
      id: 'github',
      label: 'GitHub',
      url: '', // Editable placeholder: e.g. 'https://github.com/your-handle'
      configKey: 'SOCIAL_LINKS[1].url',
    },
  ],

  SKILL_CATEGORIES: [
  {
    code: '01',
    title: 'Programming',
    items: ['Python', 'SQL'],
  },
  {
    code: '02',
    title: 'Database',
    items: ['PostgreSQL', 'SQLite'],
  },
  {
    code: '03',
    title: 'Data Science & Analytics',
    items: [
      'Pandas',
      'NumPy',
      'Matplotlib',
      'Exploratory Data Analysis',
      'Data Cleaning',
      'Feature Engineering',
    ],
  },
  {
    code: '04',
    title: 'Visualization',
    items: ['Power BI'],
  },
  {
    code: '05',
    title: 'AI & Machine Learning',
    items: ['Machine Learning', 'Artificial Intelligence', 'Agentic AI Foundations'],
  },
  {
    code: '06',
    title: 'Development',
    items: ['Flutter', 'Firebase', 'GitHub'],
  },
  ],

  FEATURED_PROJECTS: [
  {
    id: 'mindtwin',
    number: 'PROJECT 01',
    kicker: 'In Progress | Final-Year Project',
    title: 'MindTwin – AI Mental Health Monitoring Platform',
    image: 'assets/mindtwin-cover.jpg',
    imageAlt: 'MindTwin AI Mental Health Monitoring Platform concept visualization',
    description:
      'MindTwin is an AI-powered mental health monitoring platform designed to support patients and therapists through intelligent monitoring and digital twin technology.',
    features: [
      'Cross-platform Android, iOS and Web application.',
      'Role-based patient and therapist access.',
      'Mood, sleep and voice-tone tracking.',
      'Digital Twin engine.',
      'Machine Learning-based crisis-risk prediction.',
      'Therapist alerts.',
      'Scheduling and session notes.',
      'Treatment tracking and encrypted messaging.',
    ],
    technologies: ['Flutter', 'SQLite', 'Firebase FCM', 'Machine Learning', 'Provider'],
    links: [],
  },
  {
    id: 'ecommerce-pipeline',
    number: 'PROJECT 02',
    kicker: 'Data Engineering & BI',
    title: 'E-Commerce Data Pipeline & Analytics Dashboard',
    image: 'assets/ecommerce-pipeline-cover.jpg',
    imageAlt: 'E-Commerce Data Pipeline and Power BI Analytics Dashboard visualization',
    description:
      'An end-to-end data analytics project designed to extract, clean, transform and analyze e-commerce sales data to generate valuable business insights.',
    features: [
      'Data extraction and transformation.',
      'Data cleaning and preprocessing.',
      'Exploratory Data Analysis.',
      'Feature engineering.',
      'PostgreSQL database management.',
      'Interactive Power BI dashboards.',
      'Sales and customer performance insights.',
    ],
    technologies: ['Python', 'Pandas', 'NumPy', 'PostgreSQL', 'Power BI'],
    links: [
      {
        label: 'GitHub Repository',
        url: '', // Editable placeholder for E-Commerce Data Pipeline repo URL
        configKey: 'FEATURED_PROJECTS[1].links[0].url',
        variant: 'secondary',
      },
    ],
  },
  {
    id: 'project-management-tool',
    number: 'PROJECT 03',
    kicker: 'Virtual Internship – AdroIT Technologies Innovative Solutions Pvt. Ltd. (Dec 2025 – Feb 2026)',
    title: 'Project Management Tool',
    image: 'assets/project-management-cover.jpg',
    imageAlt: 'Project Management Tool dark-mode interface concept',
    description:
      'Developed a project management tool using software development practices, covering project planning through delivery and implementing core project-tracking features.',
    features: [
      'End-to-end software development workflow from planning to delivery.',
      'Core project-tracking and task organization features.',
    ],
    technologies: ['Software Engineering', 'Project Tracking', 'Structured Delivery'],
    links: [],
  },
  {
    id: 'yas-kitchen',
    number: 'PROJECT 04',
    kicker: 'Client Project | Delivered through Vmakitec',
    title: 'YAS Kitchen Website',
    image: 'assets/yaskitchen-screenshot.png',
    imageAlt: 'Screenshot of the live YAS Kitchen Service website',
    description:
      'Contributed to a real-world client website project through Vmakitec, helping establish a professional digital presence for a kitchen services business.',
    features: [
      'Live service website for YAS Kitchen Service in Chennai (chimney, gas stove, and HOB services).',
      'Structured service and pricing presentation with WhatsApp booking integration.',
      'Delivered through Vmakitec.',
    ],
    technologies: ['Client Web Delivery', 'Responsive UI', 'WhatsApp Booking Flow'],
    links: [
      {
        label: 'Visit Live Website',
        url: 'https://yaskitchen.com/',
        variant: 'live',
      },
    ],
  },
  ],

  EXPERIENCE_ROLES: [
  {
    code: 'ROLE 01',
    title: 'Co-Founder & Technology Developer',
    organization: 'Vmakitec Services and Tech Solutions',
    badge: 'MSME Registered',
    period: 'Co-Founder',
    responsibilities: [
      'Co-founded a technology startup.',
      'Developing custom software and AI-powered solutions.',
      'Working on business technology requirements.',
      'Converting real-world problems into practical technology products.',
      'Exploring business opportunities and digital transformation.',
    ],
  },
  {
    code: 'ROLE 02',
    title: 'Data Analyst – Project-Based / Fresher',
    organization: 'Independent & Project-Based Analytics',
    badge: 'Analytics',
    period: 'March 2026 – Present',
    responsibilities: [
      'Analyzing data using Python and SQL.',
      'Creating Power BI reports and dashboards.',
      'Cleaning and organizing datasets.',
      'Supporting data-driven decision-making.',
    ],
  },
  {
    code: 'ROLE 03',
    title: 'Virtual Intern',
    organization: 'AdroIT Technologies Innovative Solutions Pvt. Ltd.',
    badge: 'Internship',
    period: 'December 2025 – February 2026',
    responsibilities: [
      'Developed a Project Management Tool.',
      'Applied software development practices.',
      'Implemented core project-tracking features.',
    ],
  },
  ],

  CERTIFICATIONS: [
  {
    badge: 'Oracle University · July 2026',
    title: 'Oracle Certified Agentic AI Foundations Associate',
    issuer: 'Oracle University',
    credentialUrl: '', // Editable placeholder for Oracle credential URL
    configKey: 'CERTIFICATIONS[0].credentialUrl',
  },
  {
    badge: 'IIT Madras · Elite Certification · Jan–Apr 2026',
    title: 'NPTEL Business Intelligence & Analytics',
    issuer: 'IIT Madras (NPTEL)',
    credentialUrl: '', // Editable placeholder for NPTEL credential URL
    configKey: 'CERTIFICATIONS[1].credentialUrl',
  },
  ],

  EDUCATION_ITEMS: [
  {
    level: 'Undergraduate Degree',
    title: 'B.Tech – Artificial Intelligence & Data Science',
    institution: 'Aalim Muhammed Salegh College of Engineering, Chennai',
    badges: ['2023–2027', 'CGPA: 8.28/10'],
  },
  {
    level: 'Schooling',
    title: 'Higher Secondary (HSC) & Secondary School (SSLC)',
    institution: 'Sri Sushwani Matha Jain Vidyalaya Senior Secondary School',
    badges: ['HSC: 2023', 'SSLC: 2021'],
  },
  ],

  SERVICES: [
  {
    number: '01',
    title: 'AI & Machine Learning Solutions',
    description:
      'Designing practical machine learning models, predictive workflows, and intelligent application features tailored to real-world problems.',
  },
  {
    number: '02',
    title: 'Python Development',
    description:
      'Building clean, maintainable Python scripts, data pipelines, and backend logic for automation and analytical applications.',
  },
  {
    number: '03',
    title: 'Data Analytics & Visualization',
    description:
      'Transforming raw datasets through cleaning, preprocessing, exploratory analysis, and feature engineering into clear insights.',
  },
  {
    number: '04',
    title: 'Power BI Dashboards',
    description:
      'Creating interactive Power BI reports connected to structured SQL/PostgreSQL data to support decision-making.',
  },
  {
    number: '05',
    title: 'Website Development',
    description:
      'Crafting modern, responsive, and fast websites for businesses and startups to establish a strong digital presence.',
  },
  {
    number: '06',
    title: 'Business Automation',
    description:
      'Streamlining repetitive operational tasks and connecting digital workflows to help growing businesses save time.',
  },
  ],
};

window.PORTFOLIO_DATA = PORTFOLIO_DATA;
