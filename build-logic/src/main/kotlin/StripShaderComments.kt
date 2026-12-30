import org.gradle.api.DefaultTask
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.FileSystemOperations
import org.gradle.api.tasks.CacheableTask
import org.gradle.api.tasks.InputDirectory
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import javax.inject.Inject

/**
 * The packaged shaders without their comments and indentation: more than a third of their text, which a phone would
 * otherwise unpack, join and hash for every style it opens. Every line stays a line, so a driver's error still points
 * into the source. A file that carries a licence is left as it is.
 */
@CacheableTask
abstract class StripShaderComments : DefaultTask() {
    @get:InputDirectory
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val merged: DirectoryProperty

    @get:OutputDirectory
    abstract val stripped: DirectoryProperty

    @get:Inject
    abstract val files: FileSystemOperations

    @TaskAction
    fun strip() {
        files.sync {
            from(merged)
            into(stripped)
        }
        stripped
            .get()
            .asFile
            .walkTopDown()
            .filter { it.extension == "glsl" && it.name != SHOWN }
            .forEach { it.writeText(withoutComments(it.readText())) }
    }

    private fun withoutComments(source: String): String {
        if (LICENCE.containsMatchIn(source)) return source
        val code =
            COMMENT.replace(source) { found ->
                val comment = found.value
                when {
                    READ_BY_NATIVE.any(comment::startsWith) -> comment
                    comment.startsWith("//") -> ""
                    else -> "\n".repeat(comment.count { it == '\n' }).ifEmpty { " " }
                }
            }
        return code.lineSequence().joinToString("\n") { it.trim() }
    }

    private companion object {
        // Customize's shader editor opens on this one.
        const val SHOWN = "fluid_splat_frag.glsl"

        val LICENCE = Regex("""\bLicense\b|\bCopyright\b""", RegexOption.IGNORE_CASE)

        // GLSL has no strings, so neither mark can stand inside one.
        val COMMENT = Regex("""//[^\n]*|/\*[\s\S]*?\*/""")

        // core/viz/glsl/ShaderSource, core/viz/nodes/StyleLinks and core/viz/passes/Transition look for these.
        val READ_BY_NATIVE = listOf("//#include", "//#property", "// __GL_TRANSITION_SOURCE__")
    }
}
