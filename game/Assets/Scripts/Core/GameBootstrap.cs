using UnityEngine;

namespace Klinok.Core
{
    /// <summary>
    /// Этап 1: собирает минимальный тестовый остров целиком из кода,
    /// чтобы проверить, что сборка APK работает. Позже заменим на настоящую сцену.
    /// </summary>
    public class GameBootstrap : MonoBehaviour
    {
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Init()
        {
            if (FindObjectOfType<GameBootstrap>() != null) return;
            new GameObject("GameBootstrap").AddComponent<GameBootstrap>();
        }

        void Start()
        {
            RenderSettings.ambientLight = new Color(0.75f, 0.8f, 0.9f);

            var sun = new GameObject("Sun").AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.intensity = 1.1f;
            sun.transform.rotation = Quaternion.Euler(50, -30, 0);

            var ground = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            ground.name = "Island";
            ground.transform.localScale = new Vector3(60, 1, 60);
            ground.transform.position = new Vector3(0, -1, 0);
            ground.GetComponent<Renderer>().material.color = new Color(0.45f, 0.75f, 0.35f);

            var hero = GameObject.CreatePrimitive(PrimitiveType.Capsule);
            hero.name = "Hero";
            hero.transform.position = new Vector3(0, 1, 0);
            Destroy(hero.GetComponent<CapsuleCollider>());
            hero.AddComponent<CharacterController>();
            hero.GetComponent<Renderer>().material.color = new Color(0.25f, 0.45f, 0.95f);
            hero.AddComponent<PlayerController>();

            var cam = Camera.main;
            if (cam == null)
            {
                var c = new GameObject("Main Camera");
                c.tag = "MainCamera";
                cam = c.AddComponent<Camera>();
                c.AddComponent<AudioListener>();
            }
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = new Color(0.55f, 0.75f, 1f);
            cam.gameObject.AddComponent<FollowCamera>().target = hero.transform;
        }
    }
}
