// 2026-12-05 01:58 KST
// 로그인 쿠키 설정. 서버에서만 쓰므로 브라우저의 자바스크립트가 읽지 못하게 한다(httpOnly).
export const cookieOptions = {
  httpOnly: true,
  secure: process.env.NODE_ENV === "production",
};
