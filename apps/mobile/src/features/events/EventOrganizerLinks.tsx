import { useState } from 'react';
import { Linking, View } from 'react-native';
import { Button } from '../../design-system/ui';
import type { Schemas } from '../../services/api';
import { CommandError } from '../shared/common';

function httpsLink(value: unknown) {
  return typeof value === 'string' && /^https:\/\/[^\s]+$/i.test(value) ? value : null;
}

export function EventOrganizerLinks({
  details,
  registrationOpen,
}: {
  details: Schemas['GreenEvent']['details'];
  registrationOpen: boolean;
}) {
  const [error, setError] = useState<unknown>(null);
  const registration = registrationOpen ? httpsLink(details.registrationUrl) : null;
  const source = httpsLink(details.sourceUrl);
  if (!registration && !source) return null;

  async function open(url: string) {
    setError(null);
    try {
      await Linking.openURL(url);
    } catch (cause) {
      setError(cause);
    }
  }

  return (
    <View style={{ gap: 8 }}>
      {registration ? (
        <Button
          title="Đăng ký trên trang của ban tổ chức"
          onPress={() => void open(registration)}
        />
      ) : null}
      {source ? (
        <Button
          title="Xem thông tin từ ban tổ chức"
          variant="secondary"
          onPress={() => void open(source)}
        />
      ) : null}
      <CommandError error={error} />
    </View>
  );
}
