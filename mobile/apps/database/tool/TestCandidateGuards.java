package app.database.vault;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;

/** Run the synthetic stress set through the Android eligibility guards and ONNX. */
public final class TestCandidateGuards {
    public static void main(String[] args) throws Exception {
        int[][] counts = new int[3][3];
        try (CleanupModel model = new CleanupModel(args[0]);
             BufferedReader rows = new BufferedReader(new InputStreamReader(System.in, StandardCharsets.UTF_8))) {
            String row;
            while ((row = rows.readLine()) != null) {
                String[] fields = row.split("\t", 3);
                int label = Integer.parseInt(fields[0]);
                String value = fields[2];
                boolean accepted = fields[1].equals("url")
                    ? model.promotionUrl(value) : model.margin(value, false);
                int kind = accepted ? (value.startsWith("Generated using ") ? 1 : 2) : 0;
                counts[label][kind]++;
            }
        }
        System.out.println("Guarded candidates " + Arrays.deepToString(counts));
        assert counts[0][0] == 360 : "A protected reference was removed";
        assert counts[1][1] > 0 && counts[2][2] > 0 : "No detections";
    }
}
