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
    expect(swiftDir).toEqual([
      'CashfreeEmitter.swift',
      'CashfreeNativeVersion.swift',
      'CashfreePgApi.swift',
      'CashfreeRNVersion.swift',
    ]);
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

describe('Package.swift', () => {
  const pkg = JSON.parse(read('package.json'));
  const manifest = (): string => read('Package.swift');

  it('exposes the library product named by swiftpmConfig', () => {
    expect(pkg.swiftpmConfig.name).toBe('ReactNativeCashfreePgSdk');
    expect(manifest()).toContain('.library(name: "ReactNativeCashfreePgSdk"');
  });

  it('links all five native products at exactly 2.6.0', () => {
    const m = manifest();
    expect(m).toContain('exact: "2.6.0"');
    for (const name of [
      'CashfreePG',
      'CashfreePGUISDK',
      'CashfreePGCoreSDK',
      'CashfreeAnalyticsSDK',
      'CFNetworkSDK',
    ]) {
      expect(m).toContain(`.product(name: "${name}", package: "core-ios-sdk")`);
    }
  });

  it("uses RN's fixed relative paths and header products", () => {
    const m = manifest();
    expect(m).toContain(
      '.package(name: "ReactNative", path: "../../../../xcframeworks")'
    );
    expect(m).toContain(
      '.package(name: "React-GeneratedCode", path: "../../../ios")'
    );
    for (const name of [
      'ReactHeaders',
      'ReactNativeHeaders',
      'ReactNativeDependenciesHeaders',
    ]) {
      expect(m).toContain(`.product(name: "${name}", package: "ReactNative")`);
    }
    expect(m).toContain(
      '.product(name: "ReactAppHeaders", package: "React-GeneratedCode")'
    );
  });

  it('defines the build flags', () => {
    const m = manifest();
    expect(m).toContain('RCT_NEW_ARCH_ENABLED');
    expect(m).toContain('CASHFREE_SWIFTPM');
    expect(m).toContain('.define("DEBUG", .when(configuration: .debug))');
    expect(m).toContain('.define("NDEBUG", .when(configuration: .release))');
  });

  it('defines CASHFREE_SWIFTPM for the Swift target too', () => {
    expect(manifest()).toContain('.define("CASHFREE_SWIFTPM")');
  });

  it('links WebKit and targets iOS 15 / C++20', () => {
    const m = manifest();
    expect(m).toContain('.linkedFramework("WebKit")');
    expect(m).toContain('.iOS(.v15)');
    expect(m).toContain('.cxx20');
  });
});

describe('package.json', () => {
  const pkg = JSON.parse(read('package.json'));

  it('ships the manifest', () => {
    expect(pkg.files).toContain('Package.swift');
  });

  it('keeps the turbo tag and RN floor', () => {
    expect(pkg.publishConfig.tag).toBe('turbo');
    expect(pkg.peerDependencies['react-native']).toBe('>=0.73.0');
  });
});

describe('podspec', () => {
  it('is unchanged', () => {
    const podspec = read('react-native-cashfree-pg-sdk.podspec');
    expect(podspec).toContain('s.dependency "CashfreePG", "2.5.3"');
    expect(podspec).toContain(':ios => "13.0"');
    expect(podspec).toContain('s.frameworks = "WebKit"');
  });
});

describe('native version', () => {
  const versionFile = (): string =>
    read('ios/Swift/CashfreeNativeVersion.swift');

  it('SPM literal equals the manifest pin', () => {
    const spm = versionFile().match(
      /#if CASHFREE_SWIFTPM\s+(?:static let value = |return )?"([\d.]+)"/
    );
    const pin = read('Package.swift').match(/exact: "([\d.]+)"/);
    expect(spm).not.toBeNull();
    expect(pin).not.toBeNull();
    expect(spm![1]).toBe(pin![1]);
  });

  it('pod literal equals the podspec pin', () => {
    const pod = versionFile().match(
      /#else\s+(?:static let value = |return )?"([\d.]+)"/
    );
    const pin = read('react-native-cashfree-pg-sdk.podspec').match(
      /s\.dependency "CashfreePG", "([\d.]+)"/
    );
    expect(pod).not.toBeNull();
    expect(pin).not.toBeNull();
    expect(pod![1]).toBe(pin![1]);
  });

  it('the Swift implementation reads the constant', () => {
    expect(read('ios/Swift/CashfreePgApi.swift')).toContain(
      'CashfreeNativeVersion.value'
    );
  });
});

describe('spm-verify harness', () => {
  const script = (): string => read('scripts/spm-verify/run.sh');

  it('reads the device log after the run instead of streaming it', () => {
    // `log stream` attaches after the app has already logged its first markers.
    expect(script()).not.toContain('log stream');
    expect(script()).toContain('log show');
  });

  it('tags every marker with a per-run token', () => {
    // Every run installs an app with the same bundle id that prints the same
    // markers, so an untagged grep can PASS on an earlier run's log lines.
    const app = read('scripts/spm-verify/App.tsx');
    expect(app).toContain("const RUN = '__SPM_VERIFY_RUN__';");
    expect(app).toContain('console.log(`SPM_VERIFY ${RUN} ${text}`);');
    expect(script()).toMatch(/sed .*__SPM_VERIFY_RUN__/);
    expect(script()).toContain(`'SPM_VERIFY '"$RUN_ID"' setCallback done'`);
    expect(script()).toContain(`'SPM_VERIFY '"$RUN_ID"' upiApps='`);
    expect(script()).toContain(`'SPM_VERIFY '"$RUN_ID"' onError bogus_order '`);
    expect(script()).not.toMatch(
      /grep -aq 'SPM_VERIFY (setCallback|upiApps|onError)/
    );
  });

  it('reads only log lines written since this run launched', () => {
    expect(script()).toContain('--start "$LAUNCHED_AT"');
    expect(script()).not.toContain('--last ');
  });
});

describe('README SPM section', () => {
  const readme = (): string => read('README.md');

  it('marks build-only rows as build, not as a run', () => {
    expect(readme()).toMatch(
      /\| 0\.85\.3 \(Expo 56\) \| CocoaPods \| +\| build \|/
    );
    expect(readme()).toMatch(/\| 0\.73\.11 \| CocoaPods \| +\| build/);
    expect(readme()).not.toMatch(/\|\s*pass\s*\|/);
  });

  it('states that CocoaPods use_frameworks! is not supported yet', () => {
    expect(readme()).toContain('`use_frameworks!` is not supported yet');
    expect(readme()).not.toContain(
      'Not covered: CocoaPods with `use_frameworks!`'
    );
  });
});
