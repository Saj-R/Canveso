import base64
import io
import json
import unittest
from image_provider import create_outline, outline_prompt

PNG = b"\x89PNG\r\n\x1a\nfixture"
class ProviderTests(unittest.TestCase):
    def test_request_and_decode(self):
        seen = []
        def mock(request, timeout):
            seen.append(request)
            self.assertEqual(timeout, 180)
            return io.BytesIO(json.dumps({"data":[{"b64_json":base64.b64encode(PNG).decode()}]}).encode())
        self.assertEqual(create_outline(PNG, 2, True, opener=mock, api_key="test-only", model="configured-image-model"), PNG)
        body = json.loads(seen[0].data)
        self.assertEqual(body["n"], 1)
        self.assertNotIn("test-only", seen[0].data.decode())
        self.assertIn("closed contours", body["prompt"])
    def test_difficulty(self):
        self.assertEqual(len({outline_prompt(i, True) for i in range(1,6)}), 5)
        for value in [0,6,True,"1"]:
            with self.assertRaises(ValueError): outline_prompt(value, True)
    def test_reject_input_before_request(self):
        for image in [b"", b"not an image"]:
            with self.assertRaises(ValueError): create_outline(image, 1, True)
    def test_bad_provider_response(self):
        calls=[]
        def mock(request, timeout):
            calls.append(1)
            return io.BytesIO(b'{"data":[]}')
        with self.assertRaises(RuntimeError): create_outline(PNG, 1, False, opener=mock, api_key="test", model="configured")
        self.assertEqual(len(calls),1)
if __name__ == "__main__": unittest.main()
