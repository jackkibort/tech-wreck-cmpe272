import { describe, expect, it, vi } from 'vitest';

import { buildOidcSettings, currentPath, loadPortalConfig, safeReturnPath } from './oidcConfig';

const config = {
  authority: 'https://auth.securehr.local/realms/securehr',
  clientId: 'securehr-portal',
};

describe('OIDC settings (Section 0.5, 4.3)', () => {
  const settings = buildOidcSettings(config, 'https://securehr.local');

  it('uses the authorization code flow for the securehr-portal client', () => {
    expect(settings.authority).toBe(config.authority);
    expect(settings.client_id).toBe('securehr-portal');
    expect(settings.response_type).toBe('code');
    expect(settings.redirect_uri).toBe('https://securehr.local/');
    expect(settings.post_logout_redirect_uri).toBe('https://securehr.local/');
  });

  it('keeps tokens in memory, never in localStorage or sessionStorage', async () => {
    localStorage.clear();
    sessionStorage.clear();

    await settings.userStore?.set('user:securehr-portal', '{"access_token":"secret"}');

    expect(await settings.userStore?.get('user:securehr-portal')).toContain('secret');
    expect(localStorage.length).toBe(0);
    expect(sessionStorage.length).toBe(0);
  });

  it('renews with refresh tokens and opens no session-monitor iframe', () => {
    expect(settings.automaticSilentRenew).toBe(true);
    expect(settings.monitorSession).toBe(false);
  });
});

describe('loadPortalConfig', () => {
  it('reads /portal.json without caching', async () => {
    const fetchFn = vi.fn(() => Promise.resolve(new Response(JSON.stringify(config))));

    await expect(loadPortalConfig(fetchFn as unknown as typeof fetch)).resolves.toEqual(config);
    expect(fetchFn).toHaveBeenCalledWith('/portal.json', { cache: 'no-store' });
  });

  it('fails clearly when the file is missing', async () => {
    const fetchFn = () => Promise.resolve(new Response('', { status: 404 }));

    await expect(loadPortalConfig(fetchFn as typeof fetch)).rejects.toThrow(
      /configuration \(404\)/,
    );
  });
});

describe('return to the requested page after sign-in', () => {
  it('carries path, query and hash', () => {
    expect(currentPath({ pathname: '/employees/10012', search: '?tab=1', hash: '#salary' })).toBe(
      '/employees/10012?tab=1#salary',
    );
  });

  it('drops the sign-in callback parameters', () => {
    expect(
      currentPath({ pathname: '/', search: '?code=abc&state=xyz&session_state=s&iss=i', hash: '' }),
    ).toBe('/');
    expect(currentPath({ pathname: '/directory', search: '?q=smith&code=abc', hash: '' })).toBe(
      '/directory?q=smith',
    );
  });

  it('accepts only paths on this site (no open redirect)', () => {
    expect(safeReturnPath('/employees/10012')).toBe('/employees/10012');
    expect(safeReturnPath(undefined)).toBe('/');
    expect(safeReturnPath('https://evil.example/')).toBe('/');
    expect(safeReturnPath('//evil.example/')).toBe('/');
    expect(safeReturnPath('/\\evil.example/')).toBe('/');
    expect(safeReturnPath('/a\\b')).toBe('/');
    expect(safeReturnPath('javascript:alert(1)')).toBe('/');
    expect(safeReturnPath('/\t/evil.example/')).toBe('/');
    expect(safeReturnPath('/\n/evil.example/')).toBe('/');
  });
});
