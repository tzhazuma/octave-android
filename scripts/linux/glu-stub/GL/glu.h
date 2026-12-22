/* Minimal GLU header for the Android port.
 *
 * Android only ships OpenGL ES. Octave's GUI links desktop GL through gl4es,
 * which does not include GLU. This header only declares the subset Octave
 * compiles against; libGLU.so is a stub (see glu_stub.c) that exists so the
 * link succeeds. GLU tessellation is used by gl2ps for PS/PDF vector export,
 * which is not part of on-screen rendering.
 */
#ifndef __glu_h__
#define __glu_h__

#include <GL/gl.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct GLUquadric GLUquadric;
typedef struct GLUtesselator GLUtesselator;
typedef struct GLUnurbs GLUnurbs;
typedef void (*_GLUfuncptr) (void);

#define GLU_TRUE  GL_TRUE
#define GLU_FALSE GL_FALSE

#define GLU_SMOOTH 100000
#define GLU_FLAT   100001
#define GLU_NONE   100002

#define GLU_POINT      100010
#define GLU_LINE       100011
#define GLU_FILL       100012
#define GLU_SILHOUETTE 100013

#define GLU_OUTSIDE 100020
#define GLU_INSIDE  100021
#define GLU_TESS_MAX_COORD 1.0e150

#define GLU_TESS_WINDING_RULE 100140
#define GLU_TESS_BOUNDARY_ONLY 100141
#define GLU_TESS_TOLERANCE 100142

#define GLU_TESS_WINDING_ODD         100130
#define GLU_TESS_WINDING_NONZERO     100131
#define GLU_TESS_WINDING_POSITIVE    100132
#define GLU_TESS_WINDING_NEGATIVE    100133
#define GLU_TESS_WINDING_ABS_GEQ_TWO 100134

#define GLU_TESS_BEGIN        100100
#define GLU_TESS_VERTEX       100101
#define GLU_TESS_END          100102
#define GLU_TESS_ERROR        100103
#define GLU_TESS_EDGE_FLAG    100104
#define GLU_TESS_COMBINE      100105
#define GLU_TESS_BEGIN_DATA   100106
#define GLU_TESS_VERTEX_DATA  100107
#define GLU_TESS_END_DATA     100108
#define GLU_TESS_ERROR_DATA   100109
#define GLU_TESS_EDGE_FLAG_DATA 100110
#define GLU_TESS_COMBINE_DATA 100111

#define GLU_INVALID_ENUM   100900
#define GLU_INVALID_VALUE  100901
#define GLU_OUT_OF_MEMORY  100902
#define GLU_INVALID_OPERATION 100904

#define GLU_VERSION    100800
#define GLU_EXTENSIONS 100801

#define GLU_EXT_object_space_tess 1
#define GLU_EXT_nurbs_tessellator 1

#define GLU_PATH_LENGTH 100215
#define GLU_PARAMETRIC_ERROR 100216
#define GLU_PARAMETRIC_TOLERANCE 100217
#define GLU_SAMPLING_TOLERANCE 100203
#define GLU_DISPLAY_MODE 100204
#define GLU_SAMPLING_METHOD 100205
#define GLU_U_STEP 100206
#define GLU_V_STEP 100207
#define GLU_OUTLINE_POLYGON 100240
#define GLU_OUTLINE_PATCH 100241

extern const GLubyte *gluErrorString (GLenum errCode);
extern const GLubyte *gluGetString (GLenum name);

extern void gluTessProperty (GLUtesselator *tess, GLenum which, GLdouble data);
extern void gluGetTessProperty (GLUtesselator *tess, GLenum which, GLdouble *data);
extern void gluTessNormal (GLUtesselator *tess, GLdouble x, GLdouble y, GLdouble z);
extern void gluTessCallback (GLUtesselator *tess, GLenum which, _GLUfuncptr fn);
extern void gluTessBeginPolygon (GLUtesselator *tess, GLvoid *data);
extern void gluTessBeginContour (GLUtesselator *tess);
extern void gluTessVertex (GLUtesselator *tess, GLdouble coords[3], GLvoid *data);
extern void gluTessEndContour (GLUtesselator *tess);
extern void gluTessEndPolygon (GLUtesselator *tess);
extern void gluDeleteTess (GLUtesselator *tess);
extern GLUtesselator *gluNewTess (void);

extern void gluBeginCurve (GLUnurbs *nobj);
extern void gluBeginSurface (GLUnurbs *nobj);
extern void gluBeginTrim (GLUnurbs *nobj);
extern void gluEndCurve (GLUnurbs *nobj);
extern void gluEndSurface (GLUnurbs *nobj);
extern void gluEndTrim (GLUnurbs *nobj);
extern void gluNurbsCurve (GLUnurbs *nobj, GLint nknots, GLfloat *knot, GLint stride, GLfloat *ctlarray, GLint order, GLenum type);
extern void gluNurbsSurface (GLUnurbs *nobj, GLint sknot_count, GLfloat *sknot, GLint tknot_count, GLfloat *tknot, GLint s_stride, GLint t_stride, GLfloat *ctlarray, GLint sorder, GLint torder, GLenum type);
extern void gluPwlCurve (GLUnurbs *nobj, GLint count, GLfloat *array, GLint stride, GLenum type);
extern void gluNurbsProperty (GLUnurbs *nobj, GLenum property, GLfloat value);
extern void gluGetNurbsProperty (GLUnurbs *nobj, GLenum property, GLfloat *value);
extern void gluLoadSamplingMatrices (GLUnurbs *nobj, const GLfloat modelView[16], const GLfloat projection[16], const GLint viewport[4]);
extern void gluDeleteNurbsRenderer (GLUnurbs *nobj);
extern GLUnurbs *gluNewNurbsRenderer (void);

extern void gluBeginPolygon (GLUtesselator *tess);
extern void gluNextContour (GLUtesselator *tess, GLenum type);
extern void gluEndPolygon (GLUtesselator *tess);
#define GLU_CULLING 100201
#define GLU_AUTO_LOAD_MATRIX 100200
#define GLU_CW 100120
#define GLU_CCW 100121
#define GLU_INTERIOR 100122
#define GLU_EXTERIOR 100123
#define GLU_UNKNOWN 100124
#define GLU_BEGIN GLU_TESS_BEGIN
#define GLU_VERTEX GLU_TESS_VERTEX
#define GLU_END GLU_TESS_END
#define GLU_ERROR GLU_TESS_ERROR
#define GLU_EDGE_FLAG GLU_TESS_EDGE_FLAG

extern void gluLookAt (GLdouble eyeX, GLdouble eyeY, GLdouble eyeZ, GLdouble centerX, GLdouble centerY, GLdouble centerZ, GLdouble upX, GLdouble upY, GLdouble upZ);
extern void gluOrtho2D (GLdouble left, GLdouble right, GLdouble bottom, GLdouble top);
extern void gluPerspective (GLdouble fovy, GLdouble aspect, GLdouble zNear, GLdouble zFar);
extern void gluPickMatrix (GLdouble x, GLdouble y, GLdouble width, GLdouble height, GLint viewport[4]);
extern GLint gluProject (GLdouble objX, GLdouble objY, GLdouble objZ, const GLdouble model[16], const GLdouble proj[16], const GLint viewport[4], GLdouble *winX, GLdouble *winY, GLdouble *winZ);
extern GLint gluUnProject (GLdouble winX, GLdouble winY, GLdouble winZ, const GLdouble model[16], const GLdouble proj[16], const GLint viewport[4], GLdouble *objX, GLdouble *objY, GLdouble *objZ);
extern GLint gluUnProject4 (GLdouble winX, GLdouble winY, GLdouble winZ, GLdouble clipW, const GLdouble model[16], const GLdouble proj[16], const GLint viewport[4], GLdouble nearVal, GLdouble farVal, GLdouble *objX, GLdouble *objY, GLdouble *objZ, GLdouble *objW);
extern GLint gluScaleImage (GLenum format, GLsizei widthin, GLsizei heightin, GLenum typein, const void *datain, GLsizei widthout, GLsizei heightout, GLenum typeout, void *dataout);
extern GLint gluBuild1DMipmapLevels (GLenum target, GLint internalFormat, GLsizei width, GLenum format, GLenum type, GLint level, GLint base, GLint max, const void *data);
extern GLint gluBuild1DMipmaps (GLenum target, GLint internalFormat, GLsizei width, GLenum format, GLenum type, const void *data);
extern GLint gluBuild2DMipmapLevels (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLenum format, GLenum type, GLint level, GLint base, GLint max, const void *data);
extern GLint gluBuild2DMipmaps (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLenum format, GLenum type, const void *data);
extern GLint gluBuild3DMipmapLevels (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLsizei depth, GLenum format, GLenum type, GLint level, GLint base, GLint max, const void *data);
extern GLint gluBuild3DMipmaps (GLenum target, GLint internalFormat, GLsizei width, GLsizei height, GLsizei depth, GLenum format, GLenum type, const void *data);

extern GLUquadric *gluNewQuadric (void);
extern void gluDeleteQuadric (GLUquadric *state);
extern void gluQuadricNormals (GLUquadric *quadObject, GLenum gluNormals);
extern void gluQuadricOrientation (GLUquadric *quadObject, GLenum gluOrientation);
extern void gluQuadricDrawStyle (GLUquadric *quadObject, GLenum gluDrawStyle);
extern void gluQuadricTexture (GLUquadric *quadObject, GLboolean textureCoords);
extern void gluQuadricCallback (GLUquadric *qobj, GLenum which, _GLUfuncptr fn);
extern void gluSphere (GLUquadric *qobj, GLdouble radius, GLint slices, GLint stacks);
extern void gluCylinder (GLUquadric *qobj, GLdouble baseRadius, GLdouble topRadius, GLdouble height, GLint slices, GLint stacks);
extern void gluDisk (GLUquadric *qobj, GLdouble innerRadius, GLdouble outerRadius, GLint slices, GLint loops);
extern void gluPartialDisk (GLUquadric *qobj, GLdouble innerRadius, GLdouble outerRadius, GLint slices, GLint loops, GLdouble startAngle, GLdouble sweepAngle);

#ifdef __cplusplus
}
#endif

#endif /* __glu_h__ */
