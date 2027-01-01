// Firebase Realtime Database over REST, authorised with the service account's token.

export class Rtdb {
  constructor(url, token, fetchImpl = fetch) {
    this.url = url.replace(/\/$/, '');
    this.token = token;
    // Wrapped: Cloudflare Workers throw "Illegal invocation" when the global fetch is
    // called as a method of another object (this.fetch(...)).
    this._fetch = (...args) => fetchImpl(...args);
    this.requests = 0;
  }

  async _req(method, path, body, query = '') {
    this.requests++;
    const r = await this._fetch(`${this.url}/${path}.json${query}`, {
      method,
      headers: { authorization: `Bearer ${this.token}`, 'content-type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (!r.ok) throw new Error(`Database ${method} /${path} failed (${r.status}): ${(await r.text()).slice(0, 200)}`);
    return method === 'DELETE' ? null : r.json();
  }

  get(path, query = '') {
    return this._req('GET', path, undefined, query);
  }
  put(path, value) {
    return this._req('PUT', path, value);
  }
  /** Multi-path update: keys are paths relative to [path]. */
  patch(path, value) {
    return this._req('PATCH', path, value);
  }
  delete(path) {
    return this._req('DELETE', path);
  }
}
