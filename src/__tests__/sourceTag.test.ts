import * as fs from 'fs';
import * as path from 'path';

// Contract tests for the SDK source tag each payment carries:
// {sdk}-{flavour}-{native sdk version}-{wrapper version}-{device}-...
// Slot 3 is the native SDK version, slot 4 this React Native package's version.
// They read the native sources as text; the builds are verified separately.

const root = path.resolve(__dirname, '..', '..');
const read = (rel: string): string =>
  fs.readFileSync(path.join(root, rel), 'utf8');
const packageVersion: string = JSON.parse(read('package.json')).version;

describe('Android source tag', () => {
  const gradle = (): string => read('android/build.gradle');
  const module = (): string =>
    read(
      'android/src/main/java/com/reactnativecashfreepgsdk/CashfreePgApiModule.java'
    );

  it('exposes the package.json version as BuildConfig.RN_SDK_VERSION', () => {
    expect(gradle()).toContain(
      'new groovy.json.JsonSlurper().parse(file("$projectDir/../package.json")).version'
    );
    expect(gradle()).toMatch(
      /buildConfigField "String", "RN_SDK_VERSION", "\\"\$\{rnSdkVersion\}\\""/
    );
    expect(gradle()).toMatch(/buildFeatures\s*\{\s*buildConfig true\s*\}/);
  });

  it('sets the wrapper version once, before any payment builds its source', () => {
    const src = module();
    const start = src.indexOf('public CashfreePgApiModule(');
    const ctor = src.slice(start, src.indexOf('\n  }', start));
    expect(ctor).toContain(
      'CFPayment.CFSDKFramework.REACT_NATIVE.withVersion(BuildConfig.RN_SDK_VERSION);'
    );
  });

  it('never logs a payment payload', () => {
    const payloads = [
      'cfPaymentString',
      'sessionString',
      'upiPaymentData',
      'nbPaymentData',
      'data',
    ];
    for (const name of payloads) {
      expect(module()).not.toMatch(
        new RegExp(`Log\\.[a-z]\\([^;]*\\b${name}\\s*\\)`)
      );
    }
  });
});

describe('iOS source tag', () => {
  const swift = (): string => read('ios/Swift/CashfreePgApi.swift');
  const tags = (): string[] =>
    swift()
      .split('\n')
      .filter(
        (line) => line.includes('setPlatform(') && !/^\s*\/\//.test(line)
      );

  it('keeps the RN version constant equal to package.json', () => {
    expect(read('ios/Swift/CashfreeRNVersion.swift')).toContain(
      `static let value = "${packageVersion}"`
    );
  });

  it('puts the native version in slot 3 and the RN version in slot 4', () => {
    expect(tags().length).toBeGreaterThanOrEqual(10);
    for (const line of tags()) {
      expect(line).toMatch(
        /setPlatform\("irnx-[a-z]+-\\\(versionNumber\)-\\\(CashfreeRNVersion\.value\)-m-s-x-i-\\\(systemVersion\.prefix\(4\)\)"\)/
      );
    }
  });

  it('tags drop, UPI intent and web checkout like Android (d, i, c)', () => {
    const all = tags().join('\n');
    expect(all).toContain('"irnx-d-');
    expect(all).toContain('"irnx-i-');
    expect(all).toContain('"irnx-c-');
    expect(swift()).not.toMatch(/^\s*\/\/.*setPlatform\(/m);
  });
});
