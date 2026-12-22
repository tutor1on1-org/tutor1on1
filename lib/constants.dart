const String kDefaultAuthBaseUrl = 'https://api.tutor1on1.org';
const String kAuthBaseUrl = String.fromEnvironment(
  'AUTH_BASE_URL',
  defaultValue: kDefaultAuthBaseUrl,
);
