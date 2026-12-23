module GangRetaliation.Localization

import Codeware.Localization.*
import GangRetaliation.Translation.*

public class GRLocalizationProvider extends ModLocalizationProvider {
    public func GetPackage(language: CName) -> ref<ModLocalizationPackage> {
        switch language {
            case n"en-us": return new GREnglish();
            case n"es-es": return new GRSpanish();
            case n"es-mx": return new GRSpanish();
            default: return GRTranslation.Find(language);
        }
    }

    public func GetFallback() -> CName {
        return n"en-us";
    }
}
