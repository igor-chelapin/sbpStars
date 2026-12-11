#if UNITY_EDITOR
using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;

/// <summary>Сборка Android APK из командной строки / GitHub Actions.</summary>
public static class BuildScript
{
    const string ScenePath = "Assets/Scenes/Main.unity";

    public static void BuildAndroid()
    {
        EnsureScene();

        PlayerSettings.companyName = "KlinokRassveta";
        PlayerSettings.productName = "Клинок Рассвета";
        PlayerSettings.SetApplicationIdentifier(BuildTargetGroup.Android, "com.klinok.rassvet");
        PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel24;
        PlayerSettings.defaultInterfaceOrientation = UIOrientation.LandscapeLeft;
        PlayerSettings.SetScriptingBackend(BuildTargetGroup.Android, ScriptingImplementation.IL2CPP);
        PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
        EditorUserBuildSettings.buildAppBundle = false;

        Directory.CreateDirectory("build");
        var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions
        {
            scenes = new[] { ScenePath },
            locationPathName = "build/klinok-rassveta.apk",
            target = BuildTarget.Android,
            options = BuildOptions.None
        });

        if (report.summary.result != UnityEditor.Build.Reporting.BuildResult.Succeeded)
        {
            Debug.LogError("Сборка не удалась: " + report.summary.result);
            EditorApplication.Exit(1);
        }
    }

    static void EnsureScene()
    {
        if (File.Exists(ScenePath)) return;
        Directory.CreateDirectory("Assets/Scenes");
        Scene s = EditorSceneManager.NewScene(NewSceneSetup.DefaultGameObjects, NewSceneMode.Single);
        EditorSceneManager.SaveScene(s, ScenePath);
        AssetDatabase.Refresh();
    }
}
#endif
