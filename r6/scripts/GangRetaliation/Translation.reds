// The base class for translation mods (see translation/README.md). A translation is its own mod: a class that extends
// GRTranslation, says which language it is and defines the texts. GR finds it by itself; nothing in GR has to change.
// Keep this module, class and the text keys stable: translation mods depend on them.
module GangRetaliation.Translation

import Codeware.Localization.*

public abstract class GRTranslation extends ModLocalizationPackage {
    // The game's language code, for example n"jp-jp".
    public func Language() -> CName {
        return n"";
    }

    // The installed translation for this language, or null.
    public static func Find(language: CName) -> ref<GRTranslation> {
        let classes: array<ref<ReflectionClass>> = Reflection.GetDerivedClasses(n"GangRetaliation.Translation.GRTranslation");
        for cls in classes {
            if !cls.IsAbstract() {
                // scc warns that this cast can't succeed: it doesn't know script classes are ISerializable too
                let translation: ref<GRTranslation> = cls.MakeHandle() as GRTranslation;
                if IsDefined(translation) && Equals(translation.Language(), language) {
                    return translation;
                }
            }
        }
        return null;
    }
}
