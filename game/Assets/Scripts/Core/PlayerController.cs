using UnityEngine;

namespace Klinok.Core
{
    /// <summary>Движение героя: WASD/стрелки на ПК, виртуальный джойстик на телефоне.</summary>
    [RequireComponent(typeof(CharacterController))]
    public class PlayerController : MonoBehaviour
    {
        public float speed = 6f;
        CharacterController cc;
        float vy;

        // виртуальный джойстик (левая половина экрана)
        int stickId = -1;
        Vector2 stickOrigin, stickNow;

        void Awake() { cc = GetComponent<CharacterController>(); }

        void Update()
        {
            Vector2 input = new Vector2(Input.GetAxisRaw("Horizontal"), Input.GetAxisRaw("Vertical"));
            ReadTouch(ref input);
            if (input.sqrMagnitude > 1f) input.Normalize();

            var cam = Camera.main.transform;
            Vector3 fwd = Vector3.ProjectOnPlane(cam.forward, Vector3.up).normalized;
            Vector3 right = Vector3.ProjectOnPlane(cam.right, Vector3.up).normalized;
            Vector3 move = (fwd * input.y + right * input.x) * speed;

            vy = cc.isGrounded ? -1f : vy - 20f * Time.deltaTime;
            move.y = vy;
            cc.Move(move * Time.deltaTime);

            Vector3 flat = new Vector3(move.x, 0, move.z);
            if (flat.sqrMagnitude > 0.01f)
                transform.rotation = Quaternion.Slerp(transform.rotation, Quaternion.LookRotation(flat), 12f * Time.deltaTime);
        }

        void ReadTouch(ref Vector2 input)
        {
            foreach (var t in Input.touches)
            {
                if (t.phase == TouchPhase.Began && t.position.x < Screen.width * 0.5f && stickId < 0)
                {
                    stickId = t.fingerId; stickOrigin = t.position; stickNow = t.position;
                }
                else if (t.fingerId == stickId)
                {
                    stickNow = t.position;
                    if (t.phase == TouchPhase.Ended || t.phase == TouchPhase.Canceled) stickId = -1;
                }
            }
            if (stickId >= 0)
            {
                float radius = Screen.dpi > 0 ? Screen.dpi * 0.4f : 120f;
                input = Vector2.ClampMagnitude((stickNow - stickOrigin) / radius, 1f);
            }
        }
    }
}
