package app.database.vault;

/** Use real ONNX Runtime, including the same feature encoder as Android. */
public final class TestCleanupModel {
    public static void main(String[] args){
        try(CleanupModel model=new CleanupModel(args[0])){
            assert model.angled("For Review Only");
            assert model.angled("Evaluation Copy");
            assert model.margin("Created with StudyClub PDF editor",false);
            assert model.margin("Download free PDFs - @course123",true);
            assert model.promotionUrl("https://science.example.org/subscribe/group123");
            assert !model.promotionUrl("https://science.example.org/docs/subscribe/group123");
            assert !model.promotionUrl("https://science.example.org/invite/lesson.pdf");
            assert !model.promotionUrl("https://user@science.example.org/subscribe/group123");
            assert !model.promotionUrl("#page=6");
            assert !model.angled("Review notes for the next chapter");
            assert !model.margin("Details on PDF scanner pen reader",false);
            assert !model.margin("Read the sample created with StudyClub PDF editor",true);
            assert !model.margin("References to https://science.example.org/subscribe/group123",true);
        }
        try(CleanupModel absent=new CleanupModel(null)){
            assert !absent.angled("For Review Only");
            assert !absent.promotionUrl("https://science.example.org/subscribe/group123");
        }
        System.out.println("Offline cleanup model passed watermark, invitation and citation checks.");
    }
}
