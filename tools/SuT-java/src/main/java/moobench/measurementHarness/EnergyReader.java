package moobench.measurementHarness;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
/**
 * @author Mohamed Khaled
 */
public class EnergyReader implements AutoCloseable {

    private final FileChannel channel;
    private final ByteBuffer buffer;
    private final long maxRange;

    public EnergyReader(final Path energy_path) throws IOException {
        this.channel = FileChannel.open(energy_path, StandardOpenOption.READ);
        this.buffer = ByteBuffer.allocate(32);
        final Path maxPath = energy_path.resolveSibling("max_energy_range_uj");
        this.maxRange = Files.exists(maxPath) ? Long.parseLong(Files.readString(maxPath).trim()) : 0L;
    }

    public long read_rapl() throws IOException {
        buffer.clear();
        final int bytesRead = channel.read(buffer, 0);

        long value = 0;
        for (int i = 0; i < bytesRead; i++) {
            final byte b = buffer.get(i);
            if (b < '0' || b > '9') {
                break;
            }
            value = value * 10 + (b - '0');
        }
        return value;
    }

    public long delta(final long start, final long end) {
        final long diff = end - start;
        return (diff < 0 && maxRange > 0) ? diff + maxRange : diff;
    }

    @Override
    public void close() throws IOException {
        channel.close();
    }
}
