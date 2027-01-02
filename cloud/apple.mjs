// For tries: an Apple of our own, who signs what somebody has bought. Its root is only for APPLE_ROOT of a cloud on this computer.
import { execFileSync } from 'node:child_process';
import { createSign, X509Certificate } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';

// What a Mac has under this name is another program, which can't do it.
const openssl = ['/opt/homebrew/opt/openssl@3/bin/openssl', '/usr/local/opt/openssl@3/bin/openssl'].find(existsSync) ?? 'openssl';

export class Apple {
  folder = mkdtempSync(tmpdir() + '/apple-');
  constructor() {
    const run = (...ask) => execFileSync(openssl, ask, { cwd: this.folder, stdio: 'pipe' });
    // A certificate that vouches for another, which vouches for the one that signs, each with the mark that Apple puts on it.
    for (const [name, by, ...more] of [
      ['root', null, 'basicConstraints=critical,CA:TRUE'],
      ['middle', 'root', 'basicConstraints=critical,CA:TRUE', '1.2.840.113635.100.6.2.1=DER:0500'],
      ['leaf', 'middle', 'basicConstraints=critical,CA:FALSE', '1.2.840.113635.100.6.11.1=DER:0500'],
      // One that Apple signed for something else, as every developer has it.
      ['other', 'middle', 'basicConstraints=critical,CA:FALSE'],
    ]) {
      run('ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', name + '.key');
      run('req', '-x509', '-new', '-key', name + '.key', '-subj', `/CN=${name}`, '-days', '30', '-out', name + '.pem', ...by ? ['-CA', by + '.pem', '-CAkey', by + '.key'] : [], ...more.flatMap((one) => ['-addext', one]));
    }
  }
  read(name) { return readFileSync(`${this.folder}/${name}`); }
  get root() { return new X509Certificate(this.read('root.pem')).fingerprint256.replaceAll(':', ''); }

  sign(what, { by = 'leaf', chain = [by, 'middle', 'root'] } = {}) {
    const part = (what) => Buffer.from(JSON.stringify(what)).toString('base64url');
    const text = part({ alg: 'ES256', x5c: chain.map((one) => new X509Certificate(this.read(one + '.pem')).raw.toString('base64')) }) + '.' + part({ signedDate: Date.now(), ...what });
    return text + '.' + createSign('SHA256').update(text).sign({ key: this.read(by + '.key'), dsaEncoding: 'ieee-p1363' }, 'base64url');
  }
  /** What the app has from Apple after somebody paid. */
  bought(more = {}, how) {
    return this.sign({ bundleId: 'com.sasha.squarednotebook', productId: 'openwrite.cloud.month', environment: 'Production', originalTransactionId: '100', transactionId: '100', expiresDate: Date.now() + 3600_000, ...more }, how);
  }
  close() { rmSync(this.folder, { recursive: true, force: true }); }
}
