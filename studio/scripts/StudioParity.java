import com.google.gson.Gson;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import io.github.seu0313.lanes.MotionDocument;
import io.github.seu0313.lanes.MotionValue.Scalar;

class StudioParity {
    public static void main(String[] args) throws Exception {
        var document = MotionDocument.Companion.load(Files.readString(Path.of(args[0])));
        var branches = new ArrayList<>();
        for (boolean reduced : new boolean[] { false, true }) {
            var schedule = document.compile(reduced);
            var sampler = schedule.resolve(Map.of());
            var duration = schedule.getDuration();
            var samples = new ArrayList<>();
            for (double time : List.of(0.0, duration / 2, duration)) {
                var frame = new TreeMap<String, Map<String, Object>>();
                sampler.sample(time).forEach((id, pose) -> {
                    var values = new TreeMap<String, Object>();
                    pose.forEach((channel, value) -> values.put(channel.getProperty(), value instanceof Scalar scalar
                        ? scalar.getValue() : value));
                    frame.put(id, values);
                });
                samples.add(frame);
            }
            branches.add(Map.of("duration", duration, "samples", samples));
        }
        Files.writeString(Path.of(args[1]), new Gson().toJson(branches));
    }
}
