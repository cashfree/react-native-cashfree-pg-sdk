// Harness screen for scripts/spm-verify/run.sh. It is copied over the App.tsx of
// a freshly generated React Native app and drives the SDK across the JS <-> native
// boundary in both directions. run.sh greps the device log for the SPM_VERIFY
// markers below, so their text is part of the contract. run.sh replaces the RUN
// placeholder with a per-run token, so a marker from an earlier run never counts.
import React, { useEffect } from 'react';
import { Text, View } from 'react-native';
import {
  CFPaymentGatewayService,
  CFErrorResponse,
} from 'react-native-cashfree-pg-sdk';
import {
  CFCardPayment,
  CFEnvironment,
  CFSession,
  Card,
} from 'cashfree-pg-api-contract';

const RUN = '__SPM_VERIFY_RUN__';

const mark = (text: string): void => {
  console.log(`SPM_VERIFY ${RUN} ${text}`);
};

export default function App(): React.JSX.Element {
  useEffect(() => {
    // JS -> native: registers the native callback.
    CFPaymentGatewayService.setCallback({
      onVerify(orderID: string): void {
        mark(`onVerify ${orderID}`);
      },
      // native -> JS: the bogus session below must come back through here.
      onError(error: CFErrorResponse, orderID: string): void {
        mark(`onError ${orderID} ${error.getMessage()}`);
      },
    });
    mark('setCallback done');

    CFPaymentGatewayService.getInstalledUpiApps()
      .then((apps: string) => mark(`upiApps=${apps}`))
      .catch((e: unknown) => mark(`upiApps failed ${String(e)}`));

    try {
      const session = new CFSession(
        'bogus_session',
        'bogus_order',
        CFEnvironment.SANDBOX
      );
      const card = new Card(
        '4111111111111111',
        'Spike Test',
        '12',
        '30',
        '123',
        false
      );
      CFPaymentGatewayService.doCardPayment(new CFCardPayment(session, card));
    } catch (e: unknown) {
      mark(`doCardPayment threw ${String(e)}`);
    }
  }, []);

  return (
    <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
      <Text>SPM verify</Text>
    </View>
  );
}
