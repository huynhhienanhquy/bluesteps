import { render, screen } from '@testing-library/react-native';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { palettes } from '@bluesteps/design-tokens';
import { useApp } from '../../providers';
import { mediaBlobUri } from '../../services/media-files';
import { useResource } from '../../services/queries';
import { PostMedia } from './PostMedia';

jest.mock('../../providers', () => ({ useApp: jest.fn() }));
jest.mock('../../services/queries', () => ({ useResource: jest.fn() }));
jest.mock('../../services/media-files', () => ({ mediaBlobUri: jest.fn() }));
jest.mock('expo-audio', () => ({ useAudioPlayer: jest.fn(), useAudioPlayerStatus: jest.fn() }));

test.each([
  ['image/png', 'png'],
  ['image/jpeg', 'jpg'],
])('displays a public %s attachment with the matching cache extension', async (mimeType, ext) => {
  const asset = {
    id: 'photo',
    fileName: 'photo.' + ext,
    kind: 'image' as const,
    mimeType,
    size: 10,
  };
  const blob = new Blob(['test'], { type: mimeType });
  const download = jest.fn().mockResolvedValue(blob);
  jest.mocked(useApp).mockReturnValue({
    api: { download },
    status: 'guest',
    colors: palettes.light,
  } as unknown as ReturnType<typeof useApp>);
  jest
    .mocked(useResource)
    .mockReturnValue({ data: asset } as unknown as ReturnType<typeof useResource>);
  const uri = 'file:///cache/' + asset.fileName;
  jest.mocked(mediaBlobUri).mockResolvedValue({ uri, release: jest.fn() });
  await render(
    <QueryClientProvider client={new QueryClient()}>
      <PostMedia assets={[asset]} />
    </QueryClientProvider>,
  );
  const image = await screen.findByLabelText('Ảnh bài viết ' + asset.fileName);
  expect(image.props.source.uri).toBe(uri);
  expect(download).toHaveBeenCalledWith('/v1/media-assets/photo/content', expect.anything(), false);
  expect(mediaBlobUri).toHaveBeenLastCalledWith(blob, 'guest-photo', ext);
});
