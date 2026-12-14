<?php

namespace App\Controller;

use App\Dto\CreateUserRequest;
use App\Entity\User;
use App\Repository\UserRepository;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\PasswordHasher\Hasher\UserPasswordHasherInterface;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\CurrentUser;
use Symfony\Component\Security\Http\Attribute\IsGranted;

#[Route('/api')]
final class UserController extends AbstractController
{
    /** Dados do usuário logado (útil para conferir o token) */
    #[Route('/me', name: 'api_me', methods: ['GET'])]
    public function me(#[CurrentUser] User $user): JsonResponse
    {
        return $this->json(self::toArray($user));
    }

    /** Só administradores cadastram usuários */
    #[Route('/users', name: 'api_users_create', methods: ['POST'])]
    #[IsGranted(User::ROLE_ADMIN)]
    public function create(
        #[MapRequestPayload] CreateUserRequest $data,
        UserRepository $users,
        UserPasswordHasherInterface $hasher,
        EntityManagerInterface $em,
    ): JsonResponse {
        if ($users->findOneByEmail($data->email)) {
            return $this->json(['error' => 'Já existe um usuário com este e-mail.'], Response::HTTP_CONFLICT);
        }

        $user = (new User())
            ->setEmail($data->email)
            ->setRoles($data->admin ? [User::ROLE_ADMIN] : []);
        $user->setPassword($hasher->hashPassword($user, $data->password));

        $em->persist($user);
        $em->flush();

        return $this->json(self::toArray($user), Response::HTTP_CREATED);
    }

    /** @return array<string, mixed> */
    public static function toArray(User $user): array
    {
        return [
            'id' => $user->getId(),
            'email' => $user->getEmail(),
            'roles' => $user->getRoles(),
            'createdAt' => $user->getCreatedAt()->format(\DATE_ATOM),
        ];
    }
}
