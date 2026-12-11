using UnityEngine;

namespace Klinok.Core
{
    /// <summary>Камера от третьего лица. Q/E или свайп по правой половине экрана вращают вид.</summary>
    public class FollowCamera : MonoBehaviour
    {
        public Transform target;
        public float distance = 9f, height = 5f;
        float yaw;

        void LateUpdate()
        {
            if (target == null) return;

            if (Input.GetKey(KeyCode.Q)) yaw -= 90f * Time.deltaTime;
            if (Input.GetKey(KeyCode.E)) yaw += 90f * Time.deltaTime;
            foreach (var t in Input.touches)
                if (t.phase == TouchPhase.Moved && t.position.x > Screen.width * 0.5f)
                    yaw += t.deltaPosition.x * 0.2f;

            Quaternion rot = Quaternion.Euler(0, yaw, 0);
            Vector3 pos = target.position + rot * new Vector3(0, height, -distance);
            transform.position = Vector3.Lerp(transform.position, pos, 8f * Time.deltaTime);
            transform.LookAt(target.position + Vector3.up * 1.2f);
        }
    }
}
