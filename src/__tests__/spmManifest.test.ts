import * as fs from 'fs';
import * as path from 'path';

// Static contract tests for the Swift Package Manager support. They read the
// native sources and manifests as text: the Swift/Objective-C code itself is
// verified by building and running it (scripts/spm-verify), not by jest.

const root = path.resolve(__dirname, '..', '..');
const read = (rel: string): string =>
  fs.readFileSync(path.join(root, rel), 'utf8');

describe('iOS source layout', () => {
  it('keeps Swift sources only under ios/Swift', () => {
    const iosSwift = fs
      .readdirSync(path.join(root, 'ios'))
      .filter((f) => f.endsWith('.swift'));
    expect(iosSwift).toEqual([]);

    const swiftDir = fs
      .readdirSync(path.join(root, 'ios', 'Swift'))
      .filter((f) => f.endsWith('.swift'))
      .sort();
    expect(swiftDir).toEqual(['CashfreeEmitter.swift', 'CashfreePgApi.swift']);
  });

  it('adapter does not import the Swift module', () => {
    const adapter = read('ios/CashfreePgApiAdapter.mm');
    expect(adapter).not.toContain('Swift.h');
    expect(adapter).not.toContain('@import');
  });

  it('bridge owns the Swift import behind CASHFREE_SWIFTPM', () => {
    const bridge = read('ios/CashfreePgApiImplBridge.m');
    const ifdef = bridge.indexOf('#ifdef CASHFREE_SWIFTPM');
    const spmImport = bridge.indexOf('@import ReactNativeCashfreePgSdkSwift;');
    const elseBranch = bridge.indexOf('#else', ifdef);
    const podImport = bridge.indexOf(
      '#import "react_native_cashfree_pg_sdk-Swift.h"'
    );

    expect(ifdef).toBeGreaterThanOrEqual(0);
    expect(spmImport).toBeGreaterThan(ifdef);
    expect(elseBranch).toBeGreaterThan(spmImport);
    expect(podImport).toBeGreaterThan(elseBranch);
  });

  it('bridge declares every method the adapter exports', () => {
    const adapter = read('ios/CashfreePgApiAdapter.mm');
    const bridgeHeader = read('ios/CashfreePgApiImplBridge.h');
    const exported = [...adapter.matchAll(/RCT_EXPORT_METHOD\((\w+)/g)].map(
      (m) => m[1]
    );

    expect(exported.length).toBeGreaterThan(0);
    for (const name of exported) {
      expect(bridgeHeader).toContain(`- (void)${name}`);
    }
  });
});
